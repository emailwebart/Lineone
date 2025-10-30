"use client";

import { ColumnDef } from "@tanstack/react-table";
import { MoreHorizontal, ArrowUpDown } from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Checkbox } from "@/components/ui/checkbox";
import type { CombinedTransaction, UserRole } from "@/lib/types";
import { deletePurchase, deleteSale } from "@/lib/actions/data";
import { useToast } from "@/hooks/use-toast";
import { Badge } from "@/components/ui/badge";

const currencyFormatter = (amount: number, currency: string) => 
    new Intl.NumberFormat('en-US', { style: 'currency', currency }).format(amount);

const numberFormatter = (amount: number) => new Intl.NumberFormat('en-US').format(amount);

async function handleDelete(id: string, type: 'Purchase' | 'Sale') {
    const { toast } = useToast();
    const action = type === 'Purchase' ? deletePurchase : deleteSale;
    const result = await action(id);

    if (result.error) {
        toast({
            title: "Error",
            description: result.error,
            variant: "destructive",
        });
    } else {
        toast({
            title: "Success",
            description: result.success,
        });
    }
}

export const columns: ColumnDef<CombinedTransaction>[] = [
  {
    id: "select",
    header: ({ table }) => (
      <Checkbox
        checked={
          table.getIsAllPageRowsSelected() ||
          (table.getIsSomePageRowsSelected() && "indeterminate")
        }
        onCheckedChange={(value) => table.toggleAllPageRowsSelected(!!value)}
        aria-label="Select all"
      />
    ),
    cell: ({ row }) => (
      <Checkbox
        checked={row.getIsSelected()}
        onCheckedChange={(value) => row.toggleSelected(!!value)}
        aria-label="Select row"
      />
    ),
    enableSorting: false,
    enableHiding: false,
  },
  {
    accessorKey: "deal_date",
    header: ({ column }) => {
      return (
        <Button
          variant="ghost"
          onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}
        >
          Deal Date
          <ArrowUpDown className="ml-2 h-4 w-4" />
        </Button>
      );
    },
    cell: ({ row }) => new Date(row.original.deal_date).toLocaleDateString(),
  },
  {
    accessorKey: "type",
    header: "Type",
    cell: ({ row }) => (
        <Badge variant={row.original.type === 'Sale' ? 'default' : 'secondary'}>
            {row.original.type}
        </Badge>
    ),
    filterFn: (row, id, value) => {
        return value.includes(row.getValue(id))
    },
  },
  {
    accessorKey: "partner_name",
    header: "Partner Name",
  },
  {
    accessorKey: "minutes",
    header: "Minutes",
    cell: ({ row }) => numberFormatter(row.original.minutes),
  },
  {
    accessorKey: "rate_per_min",
    header: "Rate",
    cell: ({ row }) => currencyFormatter(row.original.rate_per_min, row.original.currency_code),
  },
  {
    accessorKey: "amount",
    header: "Amount",
    cell: ({ row }) => {
        const amount = row.original.amount;
        if (amount === null) return 'N/A';
        return (
            <div className="flex flex-col">
                <span>{currencyFormatter(amount, row.original.currency_code)}</span>
                <Badge variant="outline" className="w-fit">{row.original.currency_code}</Badge>
            </div>
        )
    }
  },
  {
    id: "actions",
    cell: ({ row, table }) => {
      const transaction = row.original;
      const { userRole } = table.options.meta as { userRole: UserRole };
      const canDelete = userRole === 'admin' || userRole === 'it';

      return (
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button variant="ghost" className="h-8 w-8 p-0">
              <span className="sr-only">Open menu</span>
              <MoreHorizontal className="h-4 w-4" />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            <DropdownMenuLabel>Actions</DropdownMenuLabel>
            {canDelete ? (
                <DropdownMenuItem onClick={() => handleDelete(transaction.id, transaction.type)}>Delete</DropdownMenuItem>
            ) : (
                <DropdownMenuItem disabled>Delete</DropdownMenuItem>
            )}
          </DropdownMenuContent>
        </DropdownMenu>
      );
    },
  },
];
