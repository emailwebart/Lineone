import { createClient } from "@/lib/supabase/server";
import DashboardStats from "./components/DashboardStats";
import ProfitChart from "./components/ProfitChart";
import { Suspense } from "react";
import { Skeleton } from "@/components/ui/skeleton";
import type { DailyGrossProfit, DailySummary } from "@/lib/types";

// Helper to get today's date in Asia/Kolkata timezone
function getTodayIST(): string {
  const now = new Date();
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Kolkata',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  });
  return formatter.format(now);
}

export default async function DashboardPage() {
  const supabase = createClient();
  const todayIST = getTodayIST();

  const { data: todaySummaryData } = await supabase
    .from('daily_summary')
    .select('*')
    .eq('day', todayIST)
    .single();

  const { data: todayProfitData } = await supabase
    .from('daily_gross_profit')
    .select('*')
    .eq('day', todayIST)
    .single();

  const fourteenDaysAgo = new Date();
  fourteenDaysAgo.setDate(fourteenDaysAgo.getDate() - 13);
  const { data: chartData } = await supabase
    .from('daily_gross_profit')
    .select('day, gross_profit')
    .gte('day', fourteenDaysAgo.toISOString().split('T')[0])
    .order('day', { ascending: true });

  const todaySummary: DailySummary | null = todaySummaryData;
  const todayProfit: DailyGrossProfit | null = todayProfitData;
  
  return (
    <div className="flex min-h-screen w-full flex-col">
      <main className="flex flex-1 flex-col gap-4 p-4 md:gap-8 md:p-8">
        <div className="grid gap-4 md:grid-cols-2 md:gap-8 lg:grid-cols-4">
          <Suspense fallback={<StatsSkeleton />}>
            <DashboardStats summary={todaySummary} profit={todayProfit} />
          </Suspense>
        </div>
        <div className="grid gap-4 md:gap-8 lg:grid-cols-2 xl:grid-cols-3">
            <Suspense fallback={<ChartSkeleton />}>
                <ProfitChart data={chartData} />
            </Suspense>
        </div>
      </main>
    </div>
  );
}

function StatsSkeleton() {
    return (
        <>
            <Skeleton className="h-32" />
            <Skeleton className="h-32" />
            <Skeleton className="h-32" />
            <Skeleton className="h-32" />
        </>
    )
}

function ChartSkeleton() {
    return (
        <div className="xl:col-span-2">
            <Skeleton className="h-[350px]" />
        </div>
    )
}
