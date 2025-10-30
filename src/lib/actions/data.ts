"use server";

import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";
import { VendorFormValues, ClientFormValues, PurchaseFormValues, SaleFormValues, PublicEntryFormValues } from "@/lib/types";

// Generic delete function
async function deleteById(tableName: string, id: string, paths: string[]) {
    const supabase = createClient();
    const { error } = await supabase.from(tableName).delete().eq("id", id);
    if (error) return { error: `Failed to delete from ${tableName}: ${error.message}` };
    
    paths.forEach(path => revalidatePath(path));

    return { success: `${tableName} deleted successfully.` };
}

// Vendor Actions
export async function saveVendor(data: VendorFormValues) {
    const supabase = createClient();
    const { error } = await supabase.from("vendors").upsert(data);
    if (error) return { error: `Failed to save vendor: ${error.message}` };
    revalidatePath("/vendors");
    revalidatePath("/transactions");
    return { success: "Vendor saved successfully." };
}

export async function deleteVendor(id: string) {
    return deleteById("vendors", id, ["/vendors"]);
}


// Client Actions
export async function saveClient(data: ClientFormValues) {
    const supabase = createClient();
    const { error } = await supabase.from("clients").upsert(data);
    if (error) return { error: `Failed to save client: ${error.message}` };
    revalidatePath("/clients");
    revalidatePath("/transactions");
    return { success: "Client saved successfully." };
}

export async function deleteClient(id: string) {
    return deleteById("clients", id, ["/clients"]);
}

// Purchase Actions
export async function savePurchase(data: PurchaseFormValues) {
    const supabase = createClient();
    const { data: vendor } = await supabase.from('vendors').select('currency_code').eq('id', data.vendor_id).single();
    if (!vendor) return { error: "Vendor not found" };

    const purchaseData = {
        ...data,
        currency_code: vendor.currency_code,
        deal_date: new Date(data.deal_date).toISOString(),
    }
    
    const { error } = await supabase.from("purchases").insert(purchaseData);
    if (error) {
        console.error(error);
        return { error: `Failed to save purchase: ${error.message}` };
    }
    revalidatePath("/purchases");
    revalidatePath("/transactions");
    return { success: "Purchase saved successfully." };
}

export async function deletePurchase(id: string) {
    return deleteById("purchases", id, ["/purchases", "/transactions"]);
}

// Sale Actions
export async function saveSale(data: SaleFormValues) {
    const supabase = createClient();

    const { data: client } = await supabase.from('clients').select('billing_currency_code').eq('id', data.client_id).single();
    if (!client) return { error: "Client not found" };

    const saleData = {
        ...data,
        currency_code: client.billing_currency_code,
        deal_date: new Date(data.deal_date).toISOString(),
    }

    const { data: newSale, error } = await supabase.from("sales").insert(saleData).select('id').single();

    if (error) {
        console.error(error);
        return { error: `Failed to save sale: ${error.message}` };
    }

    // Invoke the allocation function asynchronously
    const { error: invokeError } = await supabase.functions.invoke('allocate-sale', {
        body: { sale_id: newSale.id },
    });

    if (invokeError) {
        // This won't roll back the sale, but logs the allocation failure.
        // A more robust system might queue this for retry.
        console.error(`Allocation failed for sale ${newSale.id}:`, invokeError);
        return { error: `Sale created, but allocation failed: ${invokeError.message}. Please check inventory.` };
    }

    revalidatePath("/sales");
    revalidatePath("/transactions");
    return { success: `Sale saved successfully. ID: ${newSale.id}` };
}

export async function deleteSale(id: string) {
    return deleteById("sales", id, ["/sales", "/transactions"]);
}

// Public Entry Action
export async function savePublicEntry(data: PublicEntryFormValues) {
    if (data.transaction_type === 'purchase') {
        const purchaseData: PurchaseFormValues = {
            vendor_id: data.business_partner_id,
            deal_date: data.deal_date,
            minutes: data.minutes,
            rate_per_min: data.rate_per_min,
            notes: data.notes
        }
        return savePurchase(purchaseData);
    } else if (data.transaction_type === 'sale') {
        const saleData: SaleFormValues = {
            client_id: data.business_partner_id,
            deal_date: data.deal_date,
            minutes: data.minutes,
            rate_per_min: data.rate_per_min,
            notes: data.notes
        }
        return saveSale(saleData);
    }

    return { error: 'Invalid transaction type' };
}
