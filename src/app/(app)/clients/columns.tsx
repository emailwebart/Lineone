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
import type { ClientWithCurrency, Currency, UserRole, ClientFormValues } from "@/lib/types";
import { deleteClient } from "@/lib/actions/data";
import { useToast } from "@/hooks/use-toast";
import { ClientSheet } from "./client-sheet";

async function handleDelete(id: string) {
    const { toast } = useToast();
    const result = await deleteClient(id);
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

export const columns: ColumnDef<ClientWithCurrency>[] = [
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
    header: "Billing Currency",
    cell: ({ row }) => row.original.currencies?.name || row.original.billing_currency_code
  },
  {
    id: "actions",
    cell: ({ row, table }) => {
      const client = row.original;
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
                <ClientSheet
                    client={client as ClientFormValues}
                    currencies={currencies}
                    trigger={<DropdownMenuItem onSelect={(e) => e.preventDefault()}>Edit</DropdownMenuItem>}
                />
            ) : (
                 <DropdownMenuItem disabled>Edit</DropdownMenuItem>
            )}
            {canEdit ? (
                <DropdownMenuItem onClick={() => handleDelete(client.id)}>Delete</DropdownMenuItem>
            ) : (
                <DropdownMenuItem disabled>Delete</DropdownMenuItem>
            )}
          </DropdownMenuContent>
        </DropdownMenu>
      );
    },
  },
];
