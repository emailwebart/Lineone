"use server";

import { createClient } from "@/lib/supabase/server";
import { revalidatePath } from "next/cache";

export async function sendTestReport(reportDate: string) {
    const supabase = createClient();

    const { data: { user } } = await supabase.auth.getUser();
    if (!user) {
        return { error: "Not authenticated" };
    }

    // Ensure only admins can trigger this
    const { data: profile } = await supabase.from('profiles').select('role').eq('user_id', user.id).single();
    if (profile?.role !== 'admin') {
        return { error: "Permission denied" };
    }

    try {
        const { data, error } = await supabase.functions.invoke('email-daily-report', {
            body: { reportDate },
        });

        if (error) {
            console.error("Function invocation error:", error);
            return { error: `Failed to send report: ${error.message}` };
        }

        revalidatePath('/settings');
        return { success: `Test report for ${reportDate} sent successfully.`, data };

    } catch (e: any) {
        console.error("Catch block error:", e);
        return { error: `An unexpected error occurred: ${e.message}` };
    }
}
