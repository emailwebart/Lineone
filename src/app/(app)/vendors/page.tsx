import { createClient } from "@/lib/supabase/server";
import type { VendorWithCurrency, Currency, UserRole } from "@/lib/types";
import { DataTable } from "./data-table";
import { columns } from "./columns";

async function getVendors(): Promise<VendorWithCurrency[]> {
  const supabase = createClient();
  const { data, error } = await supabase
    .from("vendors")
    .select("*, currencies(code, name)")
    .order("name", { ascending: true });
  if (error) {
    console.error("Error fetching vendors:", error);
    return [];
  }
  return data as VendorWithCurrency[];
}

async function getCurrencies(): Promise<Currency[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('currencies').select('*').order('name');
    if (error) {
        console.error('Error fetching currencies:', error);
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

export default async function VendorsPage() {
  const vendors = await getVendors();
  const currencies = await getCurrencies();
  const userRole = await getUserRole();

  return (
    <div className="container mx-auto py-10">
      <DataTable 
        columns={columns} 
        data={vendors} 
        currencies={currencies}
        userRole={userRole}
      />
    </div>
  );
}
