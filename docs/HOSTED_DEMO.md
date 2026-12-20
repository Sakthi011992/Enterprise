# Hosted demo (test on a phone)

A free online copy of the app: the API and database on Render, the Flutter web app on GitHub Pages.

## One-time setup

1. **API + database (Render).** Sign in at render.com with GitHub, then open
   https://render.com/deploy?repo=https://github.com/Sakthi011992/Enterprise and click **Deploy Blueprint**.
   It reads `render.yaml`, creates the free Postgres and the `enterprise-pos-demo` web service, applies
   migrations and seeds the demo data on first boot. The API is then at
   `https://enterprise-pos-demo.onrender.com/api/v1`.
2. **Web app (GitHub Pages).** In the repo, Settings → Pages → Source: **GitHub Actions**. Then run the
   **Web app (GitHub Pages)** workflow (Actions tab → Run workflow), or push to `main`.
   The app is then at https://sakthi011992.github.io/Enterprise/.

If Render gives the service a different address (the name was taken), either set it on the sign-in
screen under **Server address**, or set the repo variable `DEMO_API_BASE_URL` and re-run the workflow.

## Logins

The seed's demo accounts, for example `admin` / `Admin@123`, `cashier1` / `Cashier@123`,
`manager1` / `Manager@123`. The full list is printed in the Render logs at first boot.
This is demo data with published passwords: do not put real business data in it.

## Keeping files (logos, product photos, invoices, receipts)

With `STORAGE_DRIVER=local` files are written to the container's disk, which Render wipes on every
deploy or restart. To keep them, create a private bucket and set in Render's Environment tab:

| Variable | Example (Cloudflare R2, free tier) |
| --- | --- |
| `STORAGE_DRIVER` | `s3` |
| `S3_BUCKET` | `enterprise-files` |
| `S3_ENDPOINT` | `https://<account id>.r2.cloudflarestorage.com` |
| `S3_REGION` | `auto` |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | an R2 API token with read and write on that bucket |

Keep the bucket private: the API reads from it and decides who sees what. Product photos and logos
are public; receipts, stock photos, invoices and AI uploads are only served to signed-in staff of
their own venue.

## Free tier limits

- The API sleeps after 15 minutes idle; the first request after that takes about a minute.
- The free Render database expires 30 days after creation. Delete and re-create it from the
  Blueprint to start fresh (the seed runs again on an empty database).
- AI uses the mock provider and WhatsApp/SMS only log; set real keys in Render's Environment tab if needed.
