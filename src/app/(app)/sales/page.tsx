import { createClient } from "@/lib/supabase/server";
import type { SaleWithClient, Client, UserRole } from "@/lib/types";
import { DataTable } from "./data-table";
import { columns } from "./columns";

async function getSales(): Promise<SaleWithClient[]> {
  const supabase = createClient();
  const { data, error } = await supabase
    .from("sales")
    .select("*, clients(name, billing_currency_code)")
    .order("deal_date", { ascending: false });
  if (error) {
    console.error("Error fetching sales:", error);
    return [];
  }
  return data as SaleWithClient[];
}

async function getClients(): Promise<Client[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('clients').select('*').order('name');
    if (error) {
        console.error('Error fetching clients:', error);
        return [];
    }
    return data;
}

async function getUserRole(): Promise<UserRole> {
    const supabase = createClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return 'viewer';
    const { data: profile } = await supabase.from('profiles').select('role').eq('user_id', user.id).single();
    return profile?.role || 'viewer';
}

export default async function SalesPage() {
  const sales = await getSales();
  const clients = await getClients();
  const userRole = await getUserRole();

  return (
    <div className="container mx-auto py-10">
      <DataTable 
        columns={columns} 
        data={sales} 
        clients={clients}
        userRole={userRole}
      />
    </div>
  );
}
