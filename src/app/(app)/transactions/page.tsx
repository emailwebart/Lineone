import { createClient } from "@/lib/supabase/server";
import type { CombinedTransaction, UserRole } from "@/lib/types";
import { DataTable } from "./data-table";
import { columns } from "./columns";

async function getTransactions(): Promise<CombinedTransaction[]> {
  const supabase = createClient();
  const { data, error } = await supabase
    .from("all_transactions")
    .select('*')
    .order("deal_date", { ascending: false });

  if (error) {
    console.error("Error fetching transactions:", error);
    return [];
  }
  return data as CombinedTransaction[];
}

async function getUserRole(): Promise<UserRole> {
    const supabase = createClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return 'viewer';
    const { data: profile } = await supabase.from('profiles').select('role').eq('user_id', user.id).single();
    return profile?.role || 'viewer';
}

export default async function TransactionsPage() {
  const transactions = await getTransactions();
  const userRole = await getUserRole();

  return (
    <div className="container mx-auto py-10">
      <h1 className="text-2xl font-bold mb-4">All Transactions</h1>
      <DataTable 
        columns={columns} 
        data={transactions} 
        userRole={userRole}
      />
    </div>
  );
}
