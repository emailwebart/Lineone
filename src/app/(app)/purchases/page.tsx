import { createClient } from "@/lib/supabase/server";
import type { PurchaseWithVendor, Vendor, UserRole } from "@/lib/types";
import { DataTable } from "./data-table";
import { columns } from "./columns";

async function getPurchases(): Promise<PurchaseWithVendor[]> {
  const supabase = createClient();
  const { data, error } = await supabase
    .from("purchases")
    .select("*, vendors(name, currency_code)")
    .order("deal_date", { ascending: false });
  if (error) {
    console.error("Error fetching purchases:", error);
    return [];
  }
  return data as PurchaseWithVendor[];
}

async function getVendors(): Promise<Vendor[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('vendors').select('*').order('name');
    if (error) {
        console.error('Error fetching vendors:', error);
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

export default async function PurchasesPage() {
  const purchases = await getPurchases();
  const vendors = await getVendors();
  const userRole = await getUserRole();

  return (
    <div className="container mx-auto py-10">
      <DataTable 
        columns={columns} 
        data={purchases} 
        vendors={vendors}
        userRole={userRole}
      />
    </div>
  );
}
