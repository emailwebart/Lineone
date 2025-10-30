import { createClient } from "@/lib/supabase/server";
import { EntryForm } from "./entry-form";
import type { Client, Vendor } from "@/lib/types";

async function getVendors(): Promise<Vendor[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('vendors').select('id, name, currency_code').order('name');
    if (error) {
        console.error('Error fetching vendors:', error);
        return [];
    }
    return data;
}

async function getClients(): Promise<Client[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('clients').select('id, name, billing_currency_code').order('name');
    if (error) {
        console.error('Error fetching clients:', error);
        return [];
    }
    return data;
}


export default async function EntryPage() {
    const vendors = await getVendors();
    const clients = await getClients();

    return (
        <div className="w-full min-h-screen bg-muted flex items-center justify-center">
            <div className="max-w-2xl w-full p-8">
                <EntryForm vendors={vendors} clients={clients} />
            </div>
        </div>
    )
}
