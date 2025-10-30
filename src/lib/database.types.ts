export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  public: {
    Tables: {
      attachments: {
        Row: {
          entity_id: string
          entity_type: Database["public"]["Enums"]["attachment_entity"]
          id: string
          storage_key: string
          uploaded_at: string
          uploaded_by: string | null
        }
        Insert: {
          entity_id: string
          entity_type: Database["public"]["Enums"]["attachment_entity"]
          id?: string
          storage_key: string
          uploaded_at?: string
          uploaded_by?: string | null
        }
        Update: {
          entity_id?: string
          entity_type?: Database["public"]["Enums"]["attachment_entity"]
          id?: string
          storage_key?: string
          uploaded_at?: string
          uploaded_by?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "attachments_uploaded_by_fkey"
            columns: ["uploaded_by"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      clients: {
        Row: {
          billing_currency_code: string
          contact_email: string | null
          created_at: string
          id: string
          name: string
        }
        Insert: {
          billing_currency_code: string
          contact_email?: string | null
          created_at?: string
          id?: string
          name: string
        }
        Update: {
          billing_currency_code?: string
          contact_email?: string | null
          created_at?: string
          id?: string
          name?: string
        }
        Relationships: [
          {
            foreignKeyName: "clients_billing_currency_code_fkey"
            columns: ["billing_currency_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
        ]
      }
      currencies: {
        Row: {
          code: string
          name: string
        }
        Insert: {
          code: string
          name: string
        }
        Update: {
          code?: string
          name?: string
        }
        Relationships: []
      }
      event_log: {
        Row: {
          action: string
          actor: string | null
          created_at: string
          entity_id: string | null
          entity_type: string | null
          id: number
          meta: Json | null
        }
        Insert: {
          action: string
          actor?: string | null
          created_at?: string
          entity_id?: string | null
          entity_type?: string | null
          id?: number
          meta?: Json | null
        }
        Update: {
          action?: string
          actor?: string | null
          created_at?: string
          entity_id?: string | null
          entity_type?: string | null
          id?: number
          meta?: Json | null
        }
        Relationships: [
          {
            foreignKeyName: "event_log_actor_fkey"
            columns: ["actor"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      fx_rates: {
        Row: {
          from_code: string
          rate: number
          rate_date: string
          to_code: string
        }
        Insert: {
          from_code: string
          rate: number
          rate_date: string
          to_code: string
        }
        Update: {
          from_code?: string
          rate?: number
          rate_date?: string
          to_code?: string
        }
        Relationships: [
          {
            foreignKeyName: "fx_rates_from_code_fkey"
            columns: ["from_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "fx_rates_to_code_fkey"
            columns: ["to_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
        ]
      }
      minute_pools: {
        Row: {
          created_at: string
          id: string
          minutes_purchased: number
          minutes_remaining: number
          purchase_id: string
          vendor_id: string
        }
        Insert: {
          created_at?: string
          id?: string
          minutes_purchased: number
          minutes_remaining: number
          purchase_id: string
          vendor_id: string
        }
        Update: {
          created_at?: string
          id?: string
          minutes_purchased?: number
          minutes_remaining?: number
          purchase_id?: string
          vendor_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "minute_pools_purchase_id_fkey"
            columns: ["purchase_id"]
            isOneToOne: true
            referencedRelation: "purchases"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "minute_pools_vendor_id_fkey"
            columns: ["vendor_id"]
            isOneToOne: false
            referencedRelation: "vendors"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          created_at: string
          role: Database["public"]["Enums"]["user_role"]
          user_id: string
        }
        Insert: {
          created_at?: string
          role: Database["public"]["Enums"]["user_role"]
          user_id: string
        }
        Update: {
          created_at?: string
          role?: Database["public"]["Enums"]["user_role"]
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "profiles_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
        ]
      }
      purchases: {
        Row: {
          amount: number | null
          created_at: string
          created_by: string | null
          currency_code: string
          deal_date: string
          id: string
          minutes: number
          notes: string | null
          rate_per_min: number
          vendor_id: string
        }
        Insert: {
          amount?: never
          created_at?: string
          created_by?: string | null
          currency_code?: string
          deal_date: string
          id?: string
          minutes: number
          notes?: string | null
          rate_per_min: number
          vendor_id: string
        }
        Update: {
          amount?: never
          created_at?: string
          created_by?: string | null
          currency_code?: string
          deal_date?: string
          id?: string
          minutes?: number
          notes?: string | null
          rate_per_min?: number
          vendor_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "purchases_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "purchases_currency_code_fkey"
            columns: ["currency_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
          {
            foreignKeyName: "purchases_vendor_id_fkey"
            columns: ["vendor_id"]
            isOneToOne: false
            referencedRelation: "vendors"
            referencedColumns: ["id"]
          },
        ]
      }
      sale_allocations: {
        Row: {
          id: string
          minutes_allocated: number
          pool_id: string
          sale_id: string
        }
        Insert: {
          id?: string
          minutes_allocated: number
          pool_id: string
          sale_id: string
        }
        Update: {
          id?: string
          minutes_allocated?: number
          pool_id?: string
          sale_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "sale_allocations_pool_id_fkey"
            columns: ["pool_id"]
            isOneToOne: false
            referencedRelation: "minute_pools"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "sale_allocations_sale_id_fkey"
            columns: ["sale_id"]
            isOneToOne: false
            referencedRelation: "sales"
            referencedColumns: ["id"]
          },
        ]
      }
      sales: {
        Row: {
          amount: number | null
          client_id: string
          created_at: string
          created_by: string | null
          currency_code: string
          deal_date: string
          id: string
          minutes: number
          notes: string | null
          rate_per_min: number
        }
        Insert: {
          amount?: never
          client_id: string
          created_at?: string
          created_by?: string | null
          currency_code?: string
          deal_date: string
          id?: string
          minutes: number
          notes?: string | null
          rate_per_min: number
        }
        Update: {
          amount?: never
          client_id?: string
          created_at?: string
          created_by?: string | null
          currency_code?: string
          deal_date?: string
          id?: string
          minutes?: number
          notes?: string | null
          rate_per_min?: number
        }
        Relationships: [
          {
            foreignKeyName: "sales_client_id_fkey"
            columns: ["client_id"]
            isOneToOne: false
            referencedRelation: "clients"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "sales_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "users"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "sales_currency_code_fkey"
            columns: ["currency_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
        ]
      }
      vendors: {
        Row: {
          contact_email: string | null
          created_at: string
          currency_code: string
          id: string
          name: string
        }
        Insert: {
          contact_email?: string | null
          created_at?: string
          currency_code: string
          id?: string
          name: string
        }
        Update: {
          contact_email?: string | null
          created_at?: string
          currency_code?: string
          id?: string
          name?: string
        }
        Relationships: [
          {
            foreignKeyName: "vendors_currency_code_fkey"
            columns: ["currency_code"]
            isOneToOne: false
            referencedRelation: "currencies"
            referencedColumns: ["code"]
          },
        ]
      }
    }
    Views: {
      client_pnl: {
        Row: {
          avg_sell_rate: number | null
          client_id: string | null
          day: string | null
          minutes_sold: number | null
          name: string | null
          revenue: number | null
        }
        Relationships: [
          {
            foreignKeyName: "sales_client_id_fkey"
            columns: ["client_id"]
            isOneToOne: false
            referencedRelation: "clients"
            referencedColumns: ["id"]
          },
        ]
      }
      daily_gross_profit: {
        Row: {
          cogs: number | null
          day: string | null
          gross_profit: number | null
          revenue: number | null
        }
        Relationships: []
      }
      daily_summary: {
        Row: {
          clients_served: number | null
          day: string | null
          minutes_purchased: number | null
          minutes_sold: number | null
          revenue_native: number | null
          total_cogs_native: number | null
          vendors_used: number | null
        }
        Relationships: []
      }
      vendor_pnl: {
        Row: {
          avg_cost_per_min: number | null
          day: string | null
          minutes_bought: number | null
          name: string | null
          total_cost: number | null
          vendor_id: string | null
        }
        Relationships: [
          {
            foreignKeyName: "purchases_vendor_id_fkey"
            columns: ["vendor_id"]
            isOneToOne: false
            referencedRelation: "vendors"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Functions: {
      create_minute_pool_on_purchase: {
        Args: Record<PropertyKey, never>
        Returns: unknown
      }
      get_user_role: {
        Args: Record<PropertyKey, never>
        Returns: Database["public"]["Enums"]["user_role"]
      }
      handle_sale_allocation: {
        Args: Record<PropertyKey, never>
        Returns: unknown
      }
    }
    Enums: {
      attachment_entity: "purchase" | "sale"
      user_role: "admin" | "it" | "viewer"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type PublicSchema = Database[Extract<keyof Database, "public">]

export type Tables<
  PublicTableNameOrOptions extends
    | keyof (PublicSchema["Tables"] & PublicSchema["Views"])
    | { schema: keyof Database },
  TableName extends PublicTableNameOrOptions extends { schema: keyof Database }
    ? keyof (Database[PublicTableNameOrOptions["schema"]]["Tables"] &
        Database[PublicTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = PublicTableNameOrOptions extends { schema: keyof Database }
  ? (Database[PublicTableNameOrOptions["schema"]]["Tables"] &
      Database[PublicTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : PublicTableNameOrOptions extends keyof (PublicSchema["Tables"] &
        PublicSchema["Views"])
    ? (PublicSchema["Tables"] &
        PublicSchema["Views"])[PublicTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  PublicTableNameOrOptions extends
    | keyof PublicSchema["Tables"]
    | { schema: keyof Database },
  TableName extends PublicTableNameOrOptions extends { schema: keyof Database }
    ? keyof Database[PublicTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = PublicTableNameOrOptions extends { schema: keyof Database }
  ? Database[PublicTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : PublicTableNameOrOptions extends keyof PublicSchema["Tables"]
    ? PublicSchema["Tables"][PublicTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  PublicTableNameOrOptions extends
    | keyof PublicSchema["Tables"]
    | { schema: keyof Database },
  TableName extends PublicTableNameOrOptions extends { schema: keyof Database }
    ? keyof Database[PublicTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = PublicTableNameOrOptions extends { schema: keyof Database }
  ? Database[PublicTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : PublicTableNameOrOptions extends keyof PublicSchema["Tables"]
    ? PublicSchema["Tables"][PublicTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  PublicEnumNameOrOptions extends
    | keyof PublicSchema["Enums"]
    | { schema: keyof Database },
  EnumName extends PublicEnumNameOrOptions extends { schema: keyof Database }
    ? keyof Database[PublicEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = PublicEnumNameOrOptions extends { schema: keyof Database }
  ? Database[PublicEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : PublicEnumNameOrOptions extends keyof PublicSchema["Enums"]
    ? PublicSchema["Enums"][PublicEnumNameOrOptions]
    : never
