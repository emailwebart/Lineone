# Lineone Operations Center

This is a VOIP minutes brokerage operations app built with Next.js, Supabase, and Tailwind CSS.

## Features

- **Vendor & Client Management**: CRUD operations for vendors and clients.
- **Purchase & Sale Recording**: Log purchases of VOIP minutes and sales to clients.
- **Automated FIFO Allocation**: Sales are automatically allocated to the oldest available minute pools.
- **Dashboard & Reporting**: Real-time KPIs, profit charts, and detailed reports.
- **Role-Based Access Control**: Admin, IT, and Viewer roles with distinct permissions enforced by Supabase RLS.
- **Automated EOD Reports**: A daily email summary of operations is sent via an Edge Function.

## Tech Stack

- **Framework**: [Next.js 15](https://nextjs.org/) (App Router)
- **Database**: [Supabase Postgres](https://supabase.com/database)
- **Auth**: [Supabase Auth](https://supabase.com/auth)
- **Storage**: [Supabase Storage](https://supabase.com/storage)
- **Backend**: [Supabase Edge Functions](https://supabase.com/functions) (Deno)
- **UI**: [Tailwind CSS](https://tailwindcss.com/) + [shadcn/ui](https://ui.shadcn.com/)
- **Styling**: [Poppins](https://fonts.google.com/specimen/Poppins) & [Inter](https://fonts.google.com/specimen/Inter) fonts
- **Email**: [Resend](https://resend.com/)

---

## Step-by-Step Setup Guide

### 1. Supabase Project Setup

1.  **Create Supabase Project**: Go to [supabase.com](https://supabase.com), create a new project.
2.  **Enable Auth**:
    - In your Supabase project dashboard, go to **Authentication** -> **Providers**.
    - Enable the **Email** provider. Disable "Confirm email" for easier testing if desired.
3.  **Create Storage Bucket**:
    - Go to **Storage**.
    - Click **New bucket**.
    - Name the bucket `lineone-ops`.
    - Ensure it is a **private** bucket. Public access should be turned off.

### 2. Database Schema

1.  **Apply Schema**:
    - Go to the **SQL Editor** in your Supabase dashboard.
    - Open `supabase/migrations/YYYYMMDDHHMMSS_initial_schema.sql` from this repository.
    - Copy its entire content, paste it into the SQL Editor, and click **Run**. This will create all tables, views, functions, and RLS policies.
2.  **Seed Data**:
    - In the SQL Editor, open a new query.
    - Copy the content of `supabase/seed.sql`.
    - Paste it and click **Run**. This will populate your database with initial sample data.

### 3. Deploy Edge Functions

You'll need the [Supabase CLI](https://supabase.com/docs/guides/cli). After installing and logging in (`supabase login`):

1.  **Link Project**: In your local repository root, link your project:
    ```bash
    supabase link --project-ref YOUR_PROJECT_ID
    ```
    (Find `YOUR_PROJECT_ID` in your project's URL or under Settings -> General).

2.  **Deploy Functions**:
    ```bash
    supabase functions deploy allocate-sale
    supabase functions deploy email-daily-report
    ```

### 4. Configure Secrets and Cron Job

1.  **Set Secrets**: These are required for the `email-daily-report` function. Run these commands from your terminal:
    ```bash
    supabase secrets set RESEND_API_KEY=YOUR_RESEND_API_KEY
    supabase secrets set REPORT_EMAILS="ceo@lineone.com,ops@lineone.com"
    ```
    (Replace with your actual Resend key and desired recipient emails).

2.  **Create Cron Job**: Schedule the daily report to run at 02:30 UTC from Tuesday to Friday.
    ```bash
    supabase cron create --name email-daily-report --schedule '30 2 * * 2-5' --function 'email-daily-report'
    ```
    *Note: The schedule is `30 2 * * 2-5` which corresponds to Tue, Wed, Thu, Fri.*

### 5. Next.js Application Setup

1.  **Environment Variables**:
    - Rename `.env.local.example` to `.env.local`.
    - Fill in the values from your Supabase project's **Settings -> API**:
      - `NEXT_PUBLIC_SUPABASE_URL`: Project URL
      - `NEXT_PUBLIC_SUPABASE_ANON_KEY`: Project API keys -> `anon` `public` key
      - `SUPABASE_SERVICE_ROLE_KEY`: Project API keys -> `service_role` `secret` key (Keep this secret!)

2.  **Install Dependencies & Run**:
    ```bash
    # Using pnpm (recommended)
    pnpm install
    pnpm dev

    # Using npm
    # npm install
    # npm run dev

    # Using yarn
    # yarn
    # yarn dev
    ```
    The application should now be running, typically at `http://localhost:9002`.

### 6. Create Users and Assign Roles

1.  **Create Users**:
    - In your Supabase Dashboard, go to **Authentication** -> **Users**.
    - Click **Add user** and create a few users (e.g., `admin@lineone.com`, `it@lineone.com`, `viewer@lineone.com`).
2.  **Assign Roles**:
    - Go to **Table Editor** -> `profiles` table.
    - For each user you created, you need to manually insert a row in the `profiles` table.
    - Click **Insert row**.
    - Find the `user_id` from the Auth Users list.
    - Set the `role` to one of `'admin'`, `'it'`, or `'viewer'`.
    - The `created_at` field will be set automatically.
    - Save the row.

### 7. Test the Flow

1.  **Login**: Log in with one of the users you created.
2.  **Add Purchase**: Navigate to the **Purchases** page and add a new purchase.
3.  **Add Sale**: Go to the **Sales** page and add a new sale.
4.  **Confirm Allocation**: After creating the sale, a drawer should appear showing how the sale was allocated across the available minute pools.
5.  **Check Dashboard**: The dashboard KPIs should update.
6.  **Test Email Report**:
    - Go to **Settings**.
    - Choose a date (e.g., today's date).
    - Click the "Send Test Report" button.
    - Check the recipient inbox for the EOD report. Note that the report is for the *previous IST day*.

---

## Troubleshooting

-   **Timezone Issues**: All dates are stored and processed in UTC. The EOD report specifically calculates the *previous day* based on the `Asia/Kolkata` (IST) timezone. Ensure your system time or queries account for this if you are debugging.
-   **RLS Permission Errors**: If you see "new row violates row-level security policy," it means the logged-in user's role does not permit the action. Check the user's role in the `profiles` table and the RLS policies in `supabase/migrations/YYYYMMDDHHMMSS_initial_schema.sql`.
-   **Storage/Signed URL Issues**: If you can't view or upload files, check:
    1.  The bucket name is exactly `lineone-ops`.
    2.  The bucket is **private**.
    3.  The RLS policies on `storage.objects` are correct (they are included in the schema file).
    4.  The `service_role` key is correctly set in your `.env.local` for generating upload URLs.
-   **Cron Not Firing**:
    - Check the Supabase Functions logs for the `email-daily-report` function.
    - Verify the schedule is correct by running `supabase cron list`.
    - Ensure your secrets are set correctly, as an error in the function (e.g., missing API key) will cause it to fail.
