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

## Free tier limits

- The API sleeps after 15 minutes idle; the first request after that takes about a minute.
- The free Render database expires 30 days after creation. Delete and re-create it from the
  Blueprint to start fresh (the seed runs again on an empty database).
- AI uses the mock provider and WhatsApp/SMS only log; set real keys in Render's Environment tab if needed.
