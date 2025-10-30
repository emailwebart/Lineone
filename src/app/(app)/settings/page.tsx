import { createClient } from '@/lib/supabase/server';
import { redirect } from 'next/navigation';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { TestReportForm } from './components/TestReportForm';

async function SettingsPage() {
    const supabase = createClient();
    const { data: { user } } = await supabase.auth.getUser();

    if (!user) {
        redirect('/login');
    }

    const { data: profile } = await supabase.from('profiles').select('role').eq('user_id', user.id).single();

    if (profile?.role !== 'admin') {
        return (
            <div className="flex flex-1 items-center justify-center rounded-lg border border-dashed shadow-sm">
                <div className="flex flex-col items-center gap-1 text-center">
                    <h3 className="text-2xl font-bold tracking-tight">Access Denied</h3>
                    <p className="text-sm text-muted-foreground">
                        You do not have permission to view this page.
                    </p>
                </div>
            </div>
        )
    }

    return (
        <div className="grid gap-6">
            <Card>
                <CardHeader>
                    <CardTitle>Reporting</CardTitle>
                    <CardDescription>Manage and test daily email reports.</CardDescription>
                </CardHeader>
                <CardContent>
                    <div className="mb-4">
                        <h4 className="font-semibold">Report Recipients</h4>
                        <p className="text-sm text-muted-foreground">
                            The daily report is sent to emails defined in the `REPORT_EMAILS` secret in your Supabase project settings.
                            Update it there directly.
                        </p>
                    </div>
                    <div>
                        <h4 className="font-semibold">Send Test Report</h4>
                        <p className="text-sm text-muted-foreground mb-2">
                            Trigger the daily report for a specific date. The report will be for the previous IST day relative to the date you select.
                        </p>
                        <TestReportForm />
                    </div>
                </CardContent>
            </Card>

            <Card>
                <CardHeader>
                    <CardTitle>User Management</CardTitle>
                    <CardDescription>Manage user roles and permissions.</CardDescription>
                </CardHeader>
                <CardContent>
                    <p className="text-sm text-muted-foreground">
                        User roles are managed in the `profiles` table in the Supabase database.
                        You can edit roles directly in the Supabase Table Editor.
                    </p>
                </CardContent>
            </Card>
        </div>
    );
}

export default SettingsPage;
