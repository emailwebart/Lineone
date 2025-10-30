"use client";

import { ColumnDef } from "@tanstack/react-table";
import { ArrowUpDown } from "lucide-react";
import { Button } from "@/components/ui/button";
import type { ClientPnl } from "@/lib/types";

const currencyFormatter = (amount: number | null) => 
    amount ? new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(amount) : 'N/A';

const numberFormatter = (amount: number | null) => amount ? new Intl.NumberFormat('en-US').format(amount) : 'N/A';

export const ClientPnlColumns: ColumnDef<ClientPnl>[] = [
  {
    accessorKey: "day",
    header: ({ column }) => {
      return (
        <Button
          variant="ghost"
          onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}
        >
          Date
          <ArrowUpDown className="ml-2 h-4 w-4" />
        </Button>
      );
    },
    cell: ({ row }) => new Date(row.original.day as string).toLocaleDateString(),
  },
  {
    accessorKey: "name",
    header: "Client Name",
  },
  {
    accessorKey: "minutes_sold",
    header: "Minutes Sold",
    cell: ({ row }) => numberFormatter(row.original.minutes_sold),
  },
  {
    accessorKey: "avg_sell_rate",
    header: "Avg. Sell Rate",
    cell: ({ row }) => currencyFormatter(row.original.avg_sell_rate),
  },
  {
    accessorKey: "revenue",
    header: "Revenue",
    cell: ({ row }) => currencyFormatter(row.original.revenue),
  },
];
