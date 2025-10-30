"use client";

import { ColumnDef } from "@tanstack/react-table";
import { ArrowUpDown } from "lucide-react";
import { Button } from "@/components/ui/button";
import type { VendorPnl } from "@/lib/types";

const currencyFormatter = (amount: number | null) => 
    amount ? new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(amount) : 'N/A';

const numberFormatter = (amount: number | null) => amount ? new Intl.NumberFormat('en-US').format(amount) : 'N/A';

export const VendorPnlColumns: ColumnDef<VendorPnl>[] = [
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
    header: "Vendor Name",
  },
  {
    accessorKey: "minutes_bought",
    header: "Minutes Bought",
    cell: ({ row }) => numberFormatter(row.original.minutes_bought),
  },
  {
    accessorKey: "avg_cost_per_min",
    header: "Avg. Cost/Min",
    cell: ({ row }) => currencyFormatter(row.original.avg_cost_per_min),
  },
  {
    accessorKey: "total_cost",
    header: "Total Cost",
    cell: ({ row }) => currencyFormatter(row.original.total_cost),
  },
];
