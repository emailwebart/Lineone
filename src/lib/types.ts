import type { Database } from './database.types.ts';
import { z } from 'zod';

export type Tables<T extends keyof Database['public']['Tables']> = Database['public']['Tables'][T]['Row'];
export type Views<T extends keyof Database['public']['Views']> = Database['public']['Views'][T]['Row'];
export type Enums<T extends keyof Database['public']['Enums']> = Database['public']['Enums'][T];

export type Vendor = Tables<'vendors'>;
export type Client = Tables<'clients'>;
export type Purchase = Tables<'purchases'>;
export type Sale = Tables<'sales'>;
export type Profile = Tables<'profiles'>;
export type SaleAllocation = Tables<'sale_allocations'>;
export type MinutePool = Tables<'minute_pools'>;
export type Currency = Tables<'currencies'>;

export type DailySummary = Views<'daily_summary'>;
export type DailyGrossProfit = Views<'daily_gross_profit'>;
export type VendorPnl = Views<'vendor_pnl'>;
export type ClientPnl = Views<'client_pnl'>;
export type CombinedTransaction = Views<'all_transactions'>;


export type UserRole = Enums<'user_role'>;

export type VendorWithCurrency = Vendor & {
    currencies: { code: string; name: string } | null;
}

export type ClientWithCurrency = Client & {
    currencies: { code: string; name: string } | null;
}

export type PurchaseWithVendor = Purchase & {
    vendors: { name: string, currency_code: string } | null;
}

export type SaleWithClient = Sale & {
    clients: { name: string, billing_currency_code: string } | null;
}

export type SaleAllocationDetails = SaleAllocation & {
    minute_pools: {
        id: string;
        created_at: string;
        purchases: {
            deal_date: string;
            rate_per_min: number;
            currency_code: string;
            vendors: { name: string } | null
        } | null
    } | null
}

export const VendorFormSchema = z.object({
    id: z.string().optional(),
    name: z.string().min(2, "Name must be at least 2 characters."),
    contact_email: z.string().email("Invalid email address.").optional().or(z.literal('')),
    currency_code: z.string().min(2, "Currency is required."),
});
export type VendorFormValues = z.infer<typeof VendorFormSchema>;

export const ClientFormSchema = z.object({
    id: z.string().optional(),
    name: z.string().min(2, "Name must be at least 2 characters."),
    contact_email: z.string().email("Invalid email address.").optional().or(z.literal('')),
    billing_currency_code: z.string().min(2, "Currency is required."),
});
export type ClientFormValues = z.infer<typeof ClientFormSchema>;

export const PurchaseFormSchema = z.object({
    id: z.string().optional(),
    vendor_id: z.string({ required_error: "Please select a vendor." }),
    deal_date: z.date({ required_error: "Please select a date." }),
    minutes: z.coerce.number().min(1, "Minutes must be greater than 0."),
    rate_per_min: z.coerce.number().min(0, "Rate must be a positive number."),
    notes: z.string().optional(),
});
export type PurchaseFormValues = z.infer<typeof PurchaseFormSchema>;

export const SaleFormSchema = z.object({
    id: z.string().optional(),
    client_id: z.string({ required_error: "Please select a client." }),
    deal_date: z.date({ required_error: "Please select a date." }),
    minutes: z.coerce.number().min(1, "Minutes must be greater than 0."),
    rate_per_min: z.coerce.number().min(0, "Rate must be a positive number."),
    notes: z.string().optional(),
});
export type SaleFormValues = z.infer<typeof SaleFormSchema>;

export const PublicEntryFormSchema = z.object({
    transaction_type: z.enum(['purchase', 'sale']),
    business_partner_id: z.string({ required_error: "Please select a business partner." }),
    deal_date: z.date({ required_error: "Please select a date." }),
    minutes: z.coerce.number().min(1, "Minutes must be greater than 0."),
    rate_per_min: z.coerce.number().min(0, "Rate must be a positive number."),
    notes: z.string().optional(),
});
export type PublicEntryFormValues = z.infer<typeof PublicEntryFormSchema>;
