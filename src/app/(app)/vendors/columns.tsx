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
import type { VendorWithCurrency, Currency, UserRole, VendorFormValues } from "@/lib/types";
import { deleteVendor } from "@/lib/actions/data";
import { useToast } from "@/hooks/use-toast";
import { VendorSheet } from "./vendor-sheet";

async function handleDelete(id: string) {
    const { toast } = useToast();
    const result = await deleteVendor(id);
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

export const columns: ColumnDef<VendorWithCurrency>[] = [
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
    accessorKey: "name",
    header: ({ column }) => {
      return (
        <Button
          variant="ghost"
          onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}
        >
          Name
          <ArrowUpDown className="ml-2 h-4 w-4" />
        </Button>
      );
    },
  },
  {
    accessorKey: "contact_email",
    header: "Contact Email",
  },
  {
    accessorKey: "currencies.name",
    header: "Default Currency",
    cell: ({ row }) => row.original.currencies?.name || row.original.currency_code
  },
  {
    id: "actions",
    cell: ({ row, table }) => {
      const vendor = row.original;
      const { currencies, userRole } = table.options.meta as { currencies: Currency[], userRole: UserRole };
      const canEdit = userRole === 'admin' || userRole === 'it';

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
            {canEdit ? (
                <VendorSheet
                    vendor={vendor as VendorFormValues}
                    currencies={currencies}
                    trigger={<DropdownMenuItem onSelect={(e) => e.preventDefault()}>Edit</DropdownMenuItem>}
                />
            ) : (
                <DropdownMenuItem disabled>Edit</DropdownMenuItem>
            )}
            {canEdit ? (
                <DropdownMenuItem onClick={() => handleDelete(vendor.id)}>Delete</DropdownMenuItem>
            ) : (
                <DropdownMenuItem disabled>Delete</DropdownMenuItem>
            )}
          </DropdownMenuContent>
        </DropdownMenu>
      );
    },
  },
];
