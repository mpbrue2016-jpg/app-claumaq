export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "17.1";
  };
  public: {
    Tables: {
      banners: {
        Row: {
          active: boolean;
          created_at: string;
          cta_label: string;
          id: string;
          image_url: string;
          link_sku: string | null;
          position: number;
          subtitle: string;
          title: string;
        };
        ComputedFields: never;
        Insert: {
          active?: boolean;
          created_at?: string;
          cta_label?: string;
          id?: string;
          image_url?: string;
          link_sku?: string | null;
          position?: number;
          subtitle?: string;
          title: string;
        };
        Update: {
          active?: boolean;
          created_at?: string;
          cta_label?: string;
          id?: string;
          image_url?: string;
          link_sku?: string | null;
          position?: number;
          subtitle?: string;
          title?: string;
        };
        Relationships: [];
      };
      equipment_categories: {
        Row: {
          created_at: string;
          id: string;
          name: string;
        };
        ComputedFields: never;
        Insert: {
          created_at?: string;
          id?: string;
          name: string;
        };
        Update: {
          created_at?: string;
          id?: string;
          name?: string;
        };
        Relationships: [];
      };
      equipments: {
        Row: {
          active: boolean;
          brand: string;
          category: string;
          condition: string;
          created_at: string;
          description: string;
          dimensions: string;
          id: string;
          image_url: string | null;
          model: string;
          name: string;
          sku: string;
          spec: string;
          stock: number;
          subcategory?: string;
          tag: string | null;
          warranty: string | null;
        };
        ComputedFields: never;
        Insert: {
          active?: boolean;
          brand?: string;
          category: string;
          condition?: string;
          created_at?: string;
          description?: string;
          dimensions?: string;
          id?: string;
          image_url?: string | null;
          model?: string;
          name: string;
          sku: string;
          spec?: string;
          stock?: number;
          subcategory?: string;
          tag?: string | null;
          warranty?: string | null;
        };
        Update: {
          active?: boolean;
          brand?: string;
          category?: string;
          condition?: string;
          created_at?: string;
          description?: string;
          dimensions?: string;
          id?: string;
          image_url?: string | null;
          model?: string;
          name?: string;
          sku?: string;
          spec?: string;
          stock?: number;
          subcategory?: string;
          tag?: string | null;
          warranty?: string | null;
        };
        Relationships: [];
      };
      profiles: {
        Row: {
          created_at: string;
          email: string | null;
          full_name: string | null;
          id: string;
        };
        ComputedFields: never;
        Insert: {
          created_at?: string;
          email?: string | null;
          full_name?: string | null;
          id: string;
        };
        Update: {
          created_at?: string;
          email?: string | null;
          full_name?: string | null;
          id?: string;
        };
        Relationships: [];
      };
      proposal_events: {
        Row: {
          actor: string;
          created_at: string;
          id: string;
          label: string;
          proposal_id: string;
        };
        ComputedFields: never;
        Insert: {
          actor?: string;
          created_at?: string;
          id?: string;
          label: string;
          proposal_id: string;
        };
        Update: {
          actor?: string;
          created_at?: string;
          id?: string;
          label?: string;
          proposal_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "proposal_events_proposal_id_fkey";
            columns: ["proposal_id"];
            isOneToOne: false;
            referencedRelation: "proposals";
            referencedColumns: ["id"];
          },
        ];
      };
      proposals: {
        Row: {
          address: string;
          carrier: string;
          cep: string;
          created_at: string;
          customer_name: string;
          document: string;
          equipment_details: string;
          equipment_id: string | null;
          equipment_name: string;
          freight_deadline: string;
          freight_mode: string;
          freight_notes: string;
          freight_value: number;
          id: string;
          inst1_method: string | null;
          inst1_paid_at: string | null;
          inst1_receipt: string | null;
          inst2_method: string | null;
          inst2_paid_at: string | null;
          inst2_receipt: string | null;
          invoice_issued_at: string | null;
          invoice_number: string | null;
          invoice_pdf_url: string | null;
          invoice_xml_url: string | null;
          number: number;
          order_number: number | null;
          order_stage: string | null;
          quantity: number;
          request_id: string | null;
          seller_id: string | null;
          status: string;
          unit_price: number;
          updated_at: string;
          valid_until: string;
          whatsapp: string;
        };
        ComputedFields: never;
        Insert: {
          address?: string;
          carrier?: string;
          cep?: string;
          created_at?: string;
          customer_name: string;
          document?: string;
          equipment_details?: string;
          equipment_id?: string | null;
          equipment_name: string;
          freight_deadline?: string;
          freight_mode?: string;
          freight_notes?: string;
          freight_value?: number;
          id?: string;
          inst1_method?: string | null;
          inst1_paid_at?: string | null;
          inst1_receipt?: string | null;
          inst2_method?: string | null;
          inst2_paid_at?: string | null;
          inst2_receipt?: string | null;
          invoice_issued_at?: string | null;
          invoice_number?: string | null;
          invoice_pdf_url?: string | null;
          invoice_xml_url?: string | null;
          number?: never;
          order_number?: number | null;
          order_stage?: string | null;
          quantity?: number;
          request_id?: string | null;
          seller_id?: string | null;
          status?: string;
          unit_price?: number;
          updated_at?: string;
          valid_until?: string;
          whatsapp: string;
        };
        Update: {
          address?: string;
          carrier?: string;
          cep?: string;
          created_at?: string;
          customer_name?: string;
          document?: string;
          equipment_details?: string;
          equipment_id?: string | null;
          equipment_name?: string;
          freight_deadline?: string;
          freight_mode?: string;
          freight_notes?: string;
          freight_value?: number;
          id?: string;
          inst1_method?: string | null;
          inst1_paid_at?: string | null;
          inst1_receipt?: string | null;
          inst2_method?: string | null;
          inst2_paid_at?: string | null;
          inst2_receipt?: string | null;
          invoice_issued_at?: string | null;
          invoice_number?: string | null;
          invoice_pdf_url?: string | null;
          invoice_xml_url?: string | null;
          number?: never;
          order_number?: number | null;
          order_stage?: string | null;
          quantity?: number;
          request_id?: string | null;
          seller_id?: string | null;
          status?: string;
          unit_price?: number;
          updated_at?: string;
          valid_until?: string;
          whatsapp?: string;
        };
        Relationships: [
          {
            foreignKeyName: "proposals_equipment_id_fkey";
            columns: ["equipment_id"];
            isOneToOne: false;
            referencedRelation: "equipments";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "proposals_request_id_fkey";
            columns: ["request_id"];
            isOneToOne: false;
            referencedRelation: "quote_requests";
            referencedColumns: ["id"];
          },
        ];
      };
      quote_requests: {
        Row: {
          cep: string | null;
          city: string | null;
          created_at: string;
          customer_name: string;
          equipment_id: string | null;
          equipment_name: string;
          id: string;
          protocol: number;
          quantity: number;
          status: string;
          uf: string | null;
          whatsapp: string;
        };
        ComputedFields: never;
        Insert: {
          cep?: string | null;
          city?: string | null;
          created_at?: string;
          customer_name: string;
          equipment_id?: string | null;
          equipment_name: string;
          id?: string;
          protocol?: never;
          quantity?: number;
          status?: string;
          uf?: string | null;
          whatsapp: string;
        };
        Update: {
          cep?: string | null;
          city?: string | null;
          created_at?: string;
          customer_name?: string;
          equipment_id?: string | null;
          equipment_name?: string;
          id?: string;
          protocol?: never;
          quantity?: number;
          status?: string;
          uf?: string | null;
          whatsapp?: string;
        };
        Relationships: [
          {
            foreignKeyName: "quote_requests_equipment_id_fkey";
            columns: ["equipment_id"];
            isOneToOne: false;
            referencedRelation: "equipments";
            referencedColumns: ["id"];
          },
        ];
      };
      user_roles: {
        Row: {
          id: string;
          role: Database["public"]["Enums"]["app_role"];
          user_id: string;
        };
        ComputedFields: never;
        Insert: {
          id?: string;
          role: Database["public"]["Enums"]["app_role"];
          user_id: string;
        };
        Update: {
          id?: string;
          role?: Database["public"]["Enums"]["app_role"];
          user_id?: string;
        };
        Relationships: [];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      has_role: {
        Args: {
          _role: Database["public"]["Enums"]["app_role"];
          _user_id: string;
        };
        Returns: boolean;
      };
      is_staff: { Args: { _user_id: string }; Returns: boolean };
    };
    Enums: {
      app_role: "admin" | "seller";
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
};

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">;

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">];

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R;
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R;
      }
      ? R
      : never
    : never;

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I;
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I;
      }
      ? I
      : never
    : never;

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U;
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U;
      }
      ? U
      : never
    : never;

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    keyof DefaultSchema["Enums"] | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never;

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    keyof DefaultSchema["CompositeTypes"] | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never;

export const Constants = {
  public: {
    Enums: {
      app_role: ["admin", "seller"],
    },
  },
} as const;
