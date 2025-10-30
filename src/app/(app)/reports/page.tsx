import { createClient } from "@/lib/supabase/server";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { VendorPnlTable } from "./components/vendor-pnl-table";
import { ClientPnlTable } from "./components/client-pnl-table";
import { VendorPnlColumns } from "./components/vendor-pnl-columns";
import { ClientPnlColumns } from "./components/client-pnl-columns";
import type { VendorPnl, ClientPnl } from "@/lib/types";

async function getVendorPnl(): Promise<VendorPnl[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('vendor_pnl').select('*').order('day', { ascending: false });
    if (error) {
        console.error("Error fetching vendor PNL:", error);
        return [];
    }
    return data;
}

async function getClientPnl(): Promise<ClientPnl[]> {
    const supabase = createClient();
    const { data, error } = await supabase.from('client_pnl').select('*').order('day', { ascending: false });
    if (error) {
        console.error("Error fetching client PNL:", error);
        return [];
    }
    return data;
}


export default async function ReportsPage() {
    const vendorData = await getVendorPnl();
    const clientData = await getClientPnl();

    return (
      <div className="container mx-auto py-10">
        <Tabs defaultValue="vendor">
            <TabsList className="grid w-full grid-cols-2">
                <TabsTrigger value="vendor">Vendor PnL</TabsTrigger>
                <TabsTrigger value="client">Client PnL</TabsTrigger>
            </TabsList>
            <TabsContent value="vendor">
                <VendorPnlTable columns={VendorPnlColumns} data={vendorData} />
            </TabsContent>
            <TabsContent value="client">
                <ClientPnlTable columns={ClientPnlColumns} data={clientData} />
            </TabsContent>
        </Tabs>
      </div>
    )
}
