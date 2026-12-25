# DW STORE

Responsive storefront and initial Supabase data model.

## Included
- Responsive storefront UI with a corrected mobile navigation drawer.
- Solid surfaces, inline SVG icons, accessible controls, and reduced-motion support.
- Supabase schema for products, profiles, roles, bans, wallets, wallet ledger, orders, and store settings.
- Row-level security and a server-side admin wallet adjustment function.

## Setup
1. Create a Supabase project and run `supabase/schema.sql` in its SQL Editor.
2. Create the admin login in Supabase Authentication using `dieww@store.id`; set the password directly in Supabase, never in this repository.
3. Re-run the final admin promotion UPDATE in the SQL file after creating the account if needed.
4. Configure Supabase URL and anon key in the frontend once the project is available. Never expose the service-role key in browser code.

## Pending provider integration
Hypetopup invoice creation, QRIS callback/webhook verification, wallet top-ups, and automatic order fulfillment are not wired yet. They require the official API documentation and must be implemented server-side with secrets in environment variables. The current product catalogue is demonstration data until connected to the database.
