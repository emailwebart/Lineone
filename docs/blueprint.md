# **App Name**: Lineone Operations Center

## Core Features:

- Vendor Management: Create, read, update vendor information, including contact details and currency.
- Client Management: Create, read, update client information, including billing currency and contact details.
- Purchase Recording: Record VOIP minute purchases, including vendor, date, minutes, rate, currency, and upload proof of purchase.  Automatically create associated minute pools.
- Sale Recording and Allocation: Record VOIP minute sales, including client, date, minutes, rate, currency, and notes. Automatically allocate sales across available minute pools using the 'allocate-sale' Edge Function.
- Daily Summary Report: Generate and email a daily summary report at 02:30 UTC, Tuesday through Friday, summarizing the previous Asia/Kolkata day's activities using the 'email-daily-report' Edge Function.
- Report Generation: Generate reports with date range filters for purchases, sales, and allocations, and allow CSV export for data analysis.
- Role-Based Access Control: Implement role-based access control (Admin, IT, Viewer) using Supabase RLS policies.

## Style Guidelines:

- Primary color: Deep Blue (#1A237E) to convey trust, stability, and a professional image.
- Background color: Very light gray (#F5F5F5), almost white, providing a clean and neutral backdrop for the content.
- Accent color: Soft Orange (#FFAB40), a color approximately 30 degrees to the 'left' of the primary hue (towards yellow), is used to draw attention to important UI elements like CTAs and key data points in reports. This provides a warm, inviting contrast against the primary blue.
- Headline font: 'Poppins', a geometric sans-serif for a precise, contemporary feel.
- Body font: 'Inter', a grotesque-style sans-serif for a modern, neutral, and readable feel.
- Use consistent, professional icons from a library like Phosphor Icons, ensuring clarity and ease of understanding.
- Implement a clean and responsive layout with clear sections for data tables, forms, and reports.  Use white space effectively to improve readability.
- Subtle animations, such as transitions for modal windows and loading indicators, can be used to enhance the user experience without being distracting.