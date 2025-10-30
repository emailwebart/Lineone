import {
  Card,
  CardContent,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { DollarSign, Package, ShoppingCart, Users } from "lucide-react";
import type { DailyGrossProfit, DailySummary } from "@/lib/types";

const currencyFormatter = (value: number | null) => {
    if (value === null || isNaN(value)) return '$0.00';
    return new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(value);
};

const numberFormatter = (value: number | null) => {
    if (value === null || isNaN(value)) return '0';
    return new Intl.NumberFormat('en-US').format(value);
};

export default function DashboardStats({ summary, profit }: { summary: DailySummary | null, profit: DailyGrossProfit | null }) {
  return (
    <>
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0 pb-2">
          <CardTitle className="text-sm font-medium">Total Revenue</CardTitle>
          <DollarSign className="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{currencyFormatter(profit?.revenue)}</div>
          <p className="text-xs text-muted-foreground">Today's total sales</p>
        </CardContent>
      </Card>
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0 pb-2">
          <CardTitle className="text-sm font-medium">Gross Profit</CardTitle>
          <DollarSign className="h-4 w-4 text-accent" />
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold text-accent">{currencyFormatter(profit?.gross_profit)}</div>
          <p className="text-xs text-muted-foreground">
            {profit?.revenue ? `${((profit.gross_profit ?? 0) / profit.revenue * 100).toFixed(1)}% margin` : 'N/A'}
          </p>
        </CardContent>
      </Card>
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0 pb-2">
          <CardTitle className="text-sm font-medium">Minutes Sold</CardTitle>
          <Users className="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{numberFormatter(summary?.minutes_sold)}</div>
          <p className="text-xs text-muted-foreground">To {numberFormatter(summary?.clients_served)} clients</p>
        </CardContent>
      </Card>
      <Card>
        <CardHeader className="flex flex-row items-center justify-between space-y-0 pb-2">
          <CardTitle className="text-sm font-medium">Minutes Purchased</CardTitle>
          <ShoppingCart className="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div className="text-2xl font-bold">{numberFormatter(summary?.minutes_purchased)}</div>
          <p className="text-xs text-muted-foreground">From {numberFormatter(summary?.vendors_used)} vendors</p>
        </CardContent>
      </Card>
    </>
  );
}
