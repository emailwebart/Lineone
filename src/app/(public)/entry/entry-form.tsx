"use client"

import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
  CardFooter
} from "@/components/ui/card"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Textarea } from "@/components/ui/textarea"
import { Calendar } from "@/components/ui/calendar"
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover"
import { CalendarIcon } from "lucide-react"
import { format } from "date-fns"
import { RadioGroup, RadioGroupItem } from "@/components/ui/radio-group"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useForm } from "react-hook-form"
import { zodResolver } from "@hookform/resolvers/zod"
import { PublicEntryFormSchema, type PublicEntryFormValues, type Vendor, type Client } from "@/lib/types"
import {
  Form,
  FormControl,
  FormField,
  FormItem,
  FormLabel,
  FormMessage,
} from "@/components/ui/form"
import { cn } from "@/lib/utils"
import { savePublicEntry } from "@/lib/actions/data"
import { useToast } from "@/hooks/use-toast"
import { useState, useMemo } from "react"


interface EntryFormProps {
    vendors: (Pick<Vendor, 'id' | 'name' | 'currency_code'>)[];
    clients: (Pick<Client, 'id' | 'name' | 'billing_currency_code'>)[];
}

export function EntryForm({ vendors, clients }: EntryFormProps) {
    const { toast } = useToast();
    const [transactionType, setTransactionType] = useState<"purchase" | "sale">("purchase");

    const form = useForm<PublicEntryFormValues>({
        resolver: zodResolver(PublicEntryFormSchema),
        defaultValues: {
            transaction_type: "purchase",
            deal_date: new Date(),
            minutes: 0,
            rate_per_min: 0,
            notes: "",
        },
    })

    const businessPartners = useMemo(() => {
        if (transactionType === 'purchase') {
            return vendors.map(v => ({ id: v.id, name: v.name, currency: v.currency_code }));
        }
        return clients.map(c => ({ id: c.id, name: c.name, currency: c.billing_currency_code }));
    }, [transactionType, vendors, clients]);

    const handleTypeChange = (value: "purchase" | "sale") => {
        setTransactionType(value);
        form.setValue('transaction_type', value);
        form.setValue('business_partner_id', ''); // Reset on change
    }

    async function onSubmit(data: PublicEntryFormValues) {
        const result = await savePublicEntry(data);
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
            form.reset({
                transaction_type: transactionType,
                deal_date: new Date(),
                minutes: 0,
                rate_per_min: 0,
                notes: "",
            });
        }
    }

    return (
        <Card>
            <CardHeader>
                <CardTitle>New Transaction</CardTitle>
                <CardDescription>
                    Record a new VOIP minute purchase or sale.
                </CardDescription>
            </CardHeader>
            <Form {...form}>
                <form onSubmit={form.handleSubmit(onSubmit)}>
                    <CardContent className="space-y-4">
                        <FormField
                            control={form.control}
                            name="transaction_type"
                            render={({ field }) => (
                                <FormItem className="space-y-3">
                                    <FormLabel>Transaction Type</FormLabel>
                                    <FormControl>
                                        <RadioGroup
                                            onValueChange={(value: "purchase" | "sale") => handleTypeChange(value)}
                                            defaultValue={field.value}
                                            className="flex space-x-4"
                                        >
                                            <FormItem className="flex items-center space-x-2 space-y-0">
                                                <FormControl>
                                                    <RadioGroupItem value="purchase" />
                                                </FormControl>
                                                <FormLabel className="font-normal">Purchase</FormLabel>
                                            </FormItem>
                                            <FormItem className="flex items-center space-x-2 space-y-0">
                                                <FormControl>
                                                    <RadioGroupItem value="sale" />
                                                </FormControl>
                                                <FormLabel className="font-normal">Sale</FormLabel>
                                            </FormItem>
                                        </RadioGroup>
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />

                        <FormField
                            control={form.control}
                            name="business_partner_id"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>{transactionType === 'purchase' ? 'Vendor' : 'Client'}</FormLabel>
                                    <Select onValueChange={field.onChange} value={field.value} >
                                        <FormControl>
                                        <SelectTrigger>
                                            <SelectValue placeholder={`Select a ${transactionType}`} />
                                        </SelectTrigger>
                                        </FormControl>
                                        <SelectContent>
                                            {businessPartners.map(p => (
                                                <SelectItem key={p.id} value={p.id}>{p.name} ({p.currency})</SelectItem>
                                            ))}
                                        </SelectContent>
                                    </Select>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                        <FormField
                            control={form.control}
                            name="deal_date"
                            render={({ field }) => (
                                <FormItem className="flex flex-col">
                                    <FormLabel>Deal Date</FormLabel>
                                    <Popover>
                                        <PopoverTrigger asChild>
                                        <FormControl>
                                            <Button
                                            variant={"outline"}
                                            className={cn(
                                                "w-full pl-3 text-left font-normal",
                                                !field.value && "text-muted-foreground"
                                            )}
                                            >
                                            {field.value ? (
                                                format(field.value, "PPP")
                                            ) : (
                                                <span>Pick a date</span>
                                            )}
                                            <CalendarIcon className="ml-auto h-4 w-4 opacity-50" />
                                            </Button>
                                        </FormControl>
                                        </PopoverTrigger>
                                        <PopoverContent className="w-auto p-0" align="start">
                                        <Calendar
                                            mode="single"
                                            selected={field.value}
                                            onSelect={field.onChange}
                                            disabled={(date) =>
                                                date > new Date() || date < new Date("1900-01-01")
                                            }
                                            initialFocus
                                        />
                                        </PopoverContent>
                                    </Popover>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                         <FormField
                            control={form.control}
                            name="minutes"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Minutes</FormLabel>
                                    <FormControl>
                                        <Input type="number" placeholder="10000" {...field} />
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                         <FormField
                            control={form.control}
                            name="rate_per_min"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Rate per Minute</FormLabel>
                                    <FormControl>
                                        <Input type="number" step="0.0001" placeholder="0.012" {...field} />
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                        <FormField
                            control={form.control}
                            name="notes"
                            render={({ field }) => (
                                <FormItem>
                                    <FormLabel>Notes</FormLabel>
                                    <FormControl>
                                        <Textarea placeholder="Optional notes..." {...field} />
                                    </FormControl>
                                    <FormMessage />
                                </FormItem>
                            )}
                        />
                    </CardContent>
                    <CardFooter>
                        <Button type="submit" disabled={form.formState.isSubmitting} className="w-full">
                            {form.formState.isSubmitting ? "Saving..." : "Save Transaction"}
                        </Button>
                    </CardFooter>
                </form>
            </Form>
        </Card>
    )
}
