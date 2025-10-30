import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders } from '../_shared/cors.ts';

console.log('Email Daily Report function initialized');

// Helper to get the previous day in a specific timezone
function getPreviousDayIST(): string {
  const now = new Date();
  // We want the date for the 'Asia/Kolkata' timezone
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Kolkata',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  });
  const todayInIST = new Date(formatter.format(now));
  const yesterdayInIST = new Date(todayInIST);
  yesterdayInIST.setDate(yesterdayInIST.getDate() - 1);
  
  // Return in 'YYYY-MM-DD' format
  return yesterdayInIST.toISOString().split('T')[0];
}

// Helper to format numbers as currency
const currencyFormatter = (value: number | null, currency: string = 'USD') => {
  if (value === null || isNaN(value)) return 'N/A';
  return new Intl.NumberFormat('en-US', { style: 'currency', currency, minimumFractionDigits: 2 }).format(value);
};

const numberFormatter = (value: number | null) => {
    if (value === null || isNaN(value)) return 'N/A';
    return new Intl.NumberFormat('en-US', { maximumFractionDigits: 0 }).format(value);
};

// HTML email template
function createEmailHtml(reportDate: string, summary: any, profit: any, history: any[]) {
  return `
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; color: #333; background-color: #f7f7f7; padding: 20px; }
        .container { max-width: 680px; margin: 0 auto; background-color: #fff; border-radius: 8px; box-shadow: 0 4px 12px rgba(0,0,0,0.08); overflow: hidden; }
        .header { background-color: #1A237E; color: #fff; padding: 24px; text-align: center; }
        .header h1 { margin: 0; font-size: 24px; }
        .header p { margin: 4px 0 0; font-size: 16px; opacity: 0.9; }
        .content { padding: 24px; }
        .kpi-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 24px; }
        .kpi-card { background-color: #f5f5f5; padding: 16px; border-radius: 6px; text-align: center; }
        .kpi-card h3 { margin: 0 0 4px; font-size: 14px; color: #555; text-transform: uppercase; }
        .kpi-card p { margin: 0; font-size: 22px; font-weight: 600; color: #1A237E; }
        .kpi-card .accent { color: #FFAB40; }
        .table-container { overflow-x: auto; }
        table { width: 100%; border-collapse: collapse; }
        th, td { text-align: left; padding: 12px; border-bottom: 1px solid #eee; }
        th { background-color: #f5f5f5; font-size: 12px; text-transform: uppercase; color: #555; }
        td { font-size: 14px; }
        .footer { text-align: center; padding: 16px; font-size: 12px; color: #999; }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="header">
          <h1>Lineone Daily Report</h1>
          <p>Summary for ${reportDate} (IST)</p>
        </div>
        <div class="content">
          <h2>Daily Performance</h2>
          <div class="kpi-grid">
            <div class="kpi-card">
              <h3>Revenue</h3>
              <p>${currencyFormatter(profit?.revenue, 'USD')}</p>
            </div>
            <div class="kpi-card">
              <h3>COGS</h3>
              <p>${currencyFormatter(profit?.cogs, 'USD')}</p>
            </div>
            <div class="kpi-card">
              <h3>Gross Profit</h3>
              <p class="accent">${currencyFormatter(profit?.gross_profit, 'USD')}</p>
            </div>
            <div class="kpi-card">
              <h3>Gross Margin</h3>
              <p class="accent">${profit?.revenue > 0 ? ((profit.gross_profit / profit.revenue) * 100).toFixed(2) + '%' : 'N/A'}</p>
            </div>
            <div class="kpi-card">
              <h3>Minutes Sold</h3>
              <p>${numberFormatter(summary?.minutes_sold)}</p>
            </div>
            <div class="kpi-card">
              <h3>Minutes Purchased</h3>
              <p>${numberFormatter(summary?.minutes_purchased)}</p>
            </div>
          </div>
          
          <h2>7-Day History</h2>
          <div class="table-container">
            <table>
              <thead>
                <tr>
                  <th>Date</th>
                  <th>Revenue</th>
                  <th>COGS</th>
                  <th>Gross Profit</th>
                  <th>Mins Sold</th>
                </tr>
              </thead>
              <tbody>
                ${history.map(day => `
                  <tr>
                    <td>${day.day}</td>
                    <td>${currencyFormatter(day.revenue, 'USD')}</td>
                    <td>${currencyFormatter(day.cogs, 'USD')}</td>
                    <td>${currencyFormatter(day.gross_profit, 'USD')}</td>
                    <td>${numberFormatter(day.minutes_sold)}</td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
        <div class="footer">
          <p>This is an automated report from the Lineone Operations Center.</p>
        </div>
      </div>
    </body>
    </html>
  `;
}

Deno.serve(async (req) => {
  // Handle preflight requests
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const resendApiKey = Deno.env.get('RESEND_API_KEY');
    const reportEmails = Deno.env.get('REPORT_EMAILS');

    if (!resendApiKey || !reportEmails) {
      throw new Error('Missing RESEND_API_KEY or REPORT_EMAILS environment variables.');
    }
    
    // Allow manual trigger with a specific date
    let { reportDate } = await req.json().catch(() => ({ reportDate: null }));
    if (!reportDate) {
        reportDate = getPreviousDayIST();
    }
    
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    // 1. Fetch data for the report date
    const { data: summary, error: summaryError } = await supabaseAdmin
      .from('daily_summary')
      .select('*')
      .eq('day', reportDate)
      .single();
    if (summaryError && summaryError.code !== 'PGRST116') throw summaryError; // Ignore 'single row not found'

    const { data: profit, error: profitError } = await supabaseAdmin
      .from('daily_gross_profit')
      .select('*')
      .eq('day', reportDate)
      .single();
    if (profitError && profitError.code !== 'PGRST116') throw profitError;

    // 2. Fetch 7-day history
    const sevenDaysAgo = new Date(reportDate);
    sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 6);
    
    const { data: history, error: historyError } = await supabaseAdmin
      .from('daily_summary')
      .select('day, minutes_sold, revenue_native')
      .gte('day', sevenDaysAgo.toISOString().split('T')[0])
      .lte('day', reportDate)
      .order('day', { ascending: false });
    if(historyError) throw historyError;

    // Join with profit data for history
    const { data: profitHistory, error: profitHistoryError } = await supabaseAdmin
        .from('daily_gross_profit')
        .select('day, revenue, cogs, gross_profit')
        .gte('day', sevenDaysAgo.toISOString().split('T')[0])
        .lte('day', reportDate);
    if(profitHistoryError) throw profitHistoryError;

    const profitMap = new Map(profitHistory.map(p => [p.day, p]));
    const combinedHistory = history.map(h => ({
        ...h,
        revenue: profitMap.get(h.day)?.revenue ?? h.revenue_native,
        cogs: profitMap.get(h.day)?.cogs ?? 0,
        gross_profit: profitMap.get(h.day)?.gross_profit ?? h.revenue_native,
    }));


    // 3. Generate email HTML
    const emailHtml = createEmailHtml(reportDate, summary, profit, combinedHistory);
    const subject = `Lineone Daily Operations Report - ${reportDate}`;
    
    // 4. Send email via Resend
    const resendResponse = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${resendApiKey}`,
      },
      body: JSON.stringify({
        from: 'Lineone Reports <reports@lineone.com>', // Replace with a verified domain in Resend
        to: reportEmails.split(','),
        subject: subject,
        html: emailHtml,
      }),
    });

    if (!resendResponse.ok) {
      const errorBody = await resendResponse.json();
      throw new Error(`Failed to send email: ${JSON.stringify(errorBody)}`);
    }

    // 5. Log the event
    await supabaseAdmin.from('event_log').insert({
      action: 'send_eod_report',
      entity_type: 'report',
      entity_id: null,
      meta: { reportDate, recipients: reportEmails.split(',') },
    });

    return new Response(JSON.stringify({ message: `Report for ${reportDate} sent successfully.` }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    });
  } catch (error) {
    console.error('Error in email-daily-report function:', error);
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 500,
    });
  }
});
