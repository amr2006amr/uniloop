# Uni Loop

Responsive UTHM student marketplace coursework project. Visitors can browse, save, message a seller, and post an item directly from the homepage.

## Run

Requires Node.js 20+. Run `npm run dev` and open the local URL printed by the server. Posts and compressed item photos are stored on that server in `data/listings.json` and `uploads/`, so they persist across refreshes and appear to other browsers using the same server.

The form requires a seller display name, item details, price, category, condition, and 1–5 photos. Photos are resized in the browser, checked by the server for supported image formats, and saved with the listing. A successful post appears immediately in the marketplace.

Buyers can open **Message seller** on a live seller listing and negotiate in a saved conversation. Messages can include an offered price and a proposed public campus meetup place. Sellers reply from **Inbox** on the browser they used to publish; buyers return to their thread from the same browser. There is no login or verified identity, and the website does not take payment or arrange a meetup. Conversation access keys are stored in the browser and only their hashes are stored with the seller listing/conversation on the server.

## Marketplace listings

Local development starts with 12 campus listings. The shared Vercel marketplace also adds four curated listings the first time it sees an existing seller, using that seller's inbox key so replies remain accessible. New listings use the photos selected in the homepage form.

Local development uses the Node server and stores data in `data/` and `uploads/`. Vercel deployment uses the serverless API in `api/index.js`, Supabase Postgres, and the `marketplace-images` Storage bucket so listings, photos, and messages are shared across browsers. Chat refreshes every five seconds. In this login-free project, the seller inbox is tied to the browser that posted the item; keep access to that browser to reply as the seller.

## Connect Vercel to Supabase

1. Create a Supabase project.
2. In Supabase **SQL Editor**, run [`supabase/migrations/0006_shared_marketplace.sql`](supabase/migrations/0006_shared_marketplace.sql). This creates the shared listing, chat, message, and image storage tables/bucket. Client-side access is disabled; the Vercel function uses the server-side key.
3. In Supabase **Project Settings → API Keys**, copy the Project URL and a server-only **Secret key** (`sb_secret_…`). A legacy `service_role` key is also accepted. Never put this key in browser code or commit it.
4. In Vercel **Project → Settings → Environment Variables**, add `SUPABASE_URL` and `SUPABASE_SECRET_KEY` for Production (and Preview if needed). Redeploy after saving the variables.

Use `.env.local` for local cloud-backed testing if desired; it is ignored by Git. The local Node server continues to work without Supabase and does not share its data with Vercel.

## Current features

- Browse 12 campus listings plus newly posted items.
- Search, category filtering, price sorting, item details, photo galleries, saved finds, seller inbox, and buyer/seller chat.
- Homepage selling form with client-side image resizing and server-side validation.
- Sellers can delete their own listings from the item details page; the server checks the seller key and removes related conversations and uploaded photos.
- Persistent posts and uploaded images on the local server.
- Responsive layout and reduced-motion support.

Direct payments, verified identity, public hosting, and administrator review are not connected in this login-free build. Anyone sharing the same server can browse the public listings; conversations are available only through the private browser access keys.
