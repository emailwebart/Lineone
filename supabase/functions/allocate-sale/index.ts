import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders } from '../_shared/cors.ts';

console.log('Allocate Sale function initialized');

Deno.serve(async (req) => {
  // Handle preflight requests
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { sale_id } = await req.json();
    if (!sale_id) {
      throw new Error('Missing sale_id in request body');
    }

    // Use service role key to bypass RLS for this internal process
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    // 1. Fetch the sale details
    const { data: sale, error: saleError } = await supabaseAdmin
      .from('sales')
      .select('id, minutes, created_at')
      .eq('id', sale_id)
      .single();

    if (saleError) throw saleError;
    if (!sale) throw new Error(`Sale with ID ${sale_id} not found.`);

    let minutesToAllocate = Number(sale.minutes);

    // 2. Fetch available minute pools, oldest first
    const { data: pools, error: poolsError } = await supabaseAdmin
      .from('minute_pools')
      .select('id, minutes_remaining, created_at')
      .gt('minutes_remaining', 0)
      .order('created_at', { ascending: true });

    if (poolsError) throw poolsError;

    // 3. Check for sufficient total inventory
    const totalMinutesAvailable = pools.reduce((sum, pool) => sum + Number(pool.minutes_remaining), 0);
    if (totalMinutesAvailable < minutesToAllocate) {
      return new Response(JSON.stringify({ error: 'Insufficient inventory to cover the sale.' }), {
        status: 409, // Conflict
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // 4. Perform allocation within a transaction
    // Supabase JS client doesn't directly support transactions, so we use a pg_net function or rely on triggers.
    // Here, we'll prepare the allocation records and insert them. The BEFORE INSERT trigger will handle atomicity.
    // If any allocation fails, the transaction started by that trigger call will roll back.
    // To make it fully atomic across multiple inserts, we'd need an RPC function.
    // For now, we'll insert one by one and rely on the trigger's exception to halt the process.

    const allocationsToInsert = [];
    for (const pool of pools) {
      if (minutesToAllocate <= 0) break;

      const allocationAmount = Math.min(minutesToAllocate, Number(pool.minutes_remaining));
      
      allocationsToInsert.push({
        sale_id: sale.id,
        pool_id: pool.id,
        minutes_allocated: allocationAmount,
      });
      
      minutesToAllocate -= allocationAmount;
    }

    // 5. Insert allocations. The trigger will handle decrementing and validation.
    const { error: allocationError } = await supabaseAdmin
      .from('sale_allocations')
      .insert(allocationsToInsert);
    
    if (allocationError) {
      // This indicates a potential race condition or logic failure, as our initial check passed.
      // The trigger would have thrown an error.
      console.error('Allocation insertion failed:', allocationError);
      // Attempt to clean up any partial allocations for this sale if any got through before the error.
      await supabaseAdmin.from('sale_allocations').delete().eq('sale_id', sale_id);
      throw new Error(`Allocation failed: ${allocationError.message}`);
    }

    // 6. Log the event
    await supabaseAdmin.from('event_log').insert({
      action: 'allocate_sale',
      entity_type: 'sale',
      entity_id: sale_id,
      meta: { allocations: allocationsToInsert },
    });

    return new Response(JSON.stringify({ message: 'Sale allocated successfully.', allocations: allocationsToInsert }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    });
  } catch (error) {
    console.error('Error in allocate-sale function:', error);
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 500,
    });
  }
});
