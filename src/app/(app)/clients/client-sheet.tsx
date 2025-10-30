"use client"

import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
  SheetTrigger,
  SheetFooter,
  SheetClose
} from "@/components/ui/sheet"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useForm } from "react-hook-form"
import { zodResolver } from "@hookform/resolvers/zod"
import { ClientFormSchema, type ClientFormValues, type Currency } from "@/lib/types"
import {
  Form,
  FormControl,
  FormField,
  FormItem,
  FormLabel,
  FormMessage,
} from "@/components/ui/form"
import { saveClient } from "@/lib/actions/data"
import { useToast } from "@/hooks/use-toast"
import { useState } from "react"


interface ClientSheetProps {
    client?: ClientFormValues;
    currencies: Currency[];
    children?: React.ReactNode;
    trigger?: React.ReactNode;
}

export function ClientSheet({ client, currencies, children, trigger }: ClientSheetProps) {
    const { toast } = useToast();
    const [open, setOpen] = useState(false);

    const form = useForm<ClientFormValues>({
        resolver: zodResolver(ClientFormSchema),
        defaultValues: client || {
            name: "",
            contact_email: "",
            billing_currency_code: "USD",
        },
    })

    async function onSubmit(data: ClientFormValues) {
        const result = await saveClient(data);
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
            setOpen(false);
        }
    }

    return (
        <Sheet open={open} onOpenChange={setOpen}>
            <SheetTrigger asChild>
                {trigger ? trigger : children}
            </SheetTrigger>
            <SheetContent>
                <SheetHeader>
                    <SheetTitle>{client ? 'Edit Client' : 'Add Client'}</SheetTitle>
                    <SheetDescription>
                        {client ? "Edit the client details below." : "Enter the details for the new client."}
                    </SheetDescription>
                </SheetHeader>
                <Form {...form}>
                    <form onSubmit={form.handleSubmit(onSubmit)} className="space-y-8 mt-4">
                        <FormField
                            control={form.control}
                            name="name"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Client Name</FormLabel>
                                    <FormControl>
                                        <Input placeholder="Enterprise Connect" {...field} />
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                        <FormField
                            control={form.control}
                            name="contact_email"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Contact Email</FormLabel>
                                    <FormControl>
                                        <Input placeholder="billing@example.com" {...field} />
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                        <FormField
                            control={form.control}
                            name="billing_currency_code"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Billing Currency</FormLabel>
                                    <Select onValueChange={field.onChange} defaultValue={field.value}>
                                        <FormControl>
                                        <SelectTrigger>
                                            <SelectValue placeholder="Select a currency" />
                                        </SelectTrigger>
                                        </FormControl>
                                        <SelectContent>
                                            {currencies.map(c => (
                                                <SelectItem key={c.code} value={c.code}>{c.name}</SelectItem>
                                            ))}
                                        </SelectContent>
                                    </Select>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />

                        <SheetFooter>
                            <SheetClose asChild>
                                <Button type="button" variant="ghost">Cancel</Button>
                            </SheetClose>
                            <Button type="submit" disabled={form.formState.isSubmitting}>
                                {form.formState.isSubmitting ? "Saving..." : "Save Client"}
                            </Button>
                        </SheetFooter>
                    </form>
                </Form>
            </SheetContent>
        </Sheet>
    )
}
