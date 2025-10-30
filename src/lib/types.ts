import type { Database } from './database.types.ts';

export type Tables<T extends keyof Database['public']['Tables']> = Database['public']['Tables'][T]['Row'];
export type Enums<T extends keyof Database['public']['Enums']> = Database['public']['Enums'][T];

export type Vendor = Tables<'vendors'>;
export type Client = Tables<'clients'>;
export type Purchase = Tables<'purchases'>;
export type Sale = Tables<'sales'>;
export type Profile = Tables<'profiles'>;
export type SaleAllocation = Tables<'sale_allocations'>;
export type MinutePool = Tables<'minute_pools'>;

export type DailySummary = Database['public']['Views']['daily_summary']['Row'];
export type DailyGrossProfit = Database['public']['Views']['daily_gross_profit']['Row'];

export type UserRole = Enums<'user_role'>;
