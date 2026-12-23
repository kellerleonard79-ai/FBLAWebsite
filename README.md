# FBLAWebsite

The Pensacola High School SGA website, built for FBLA Website Coding &
Development, written in plain HTML, CSS, and JavaScript. Supabase is the
backend, and Cloudflare Pages hosts the site.

## Folder layout

```text
index.html            Home page
pages/                Other pages
  archives.html       Lucy
  sources.html        Lucy
css/
  base.css            Peyton
  layout.css          Peyton
js/
  layout.js           Peyton
  supabase.js         Keller
  login.js            Keller
  permissions.js      Keller
  archives.js         Lucy
supabase/migrations/  Database setup files (Keller)
assets/images/        Pictures
assets/fonts/         Fonts
vendor/               Code from other people, saved so it works offline
```

## Run the site locally

You need Python 3.

1. Open a terminal in this folder.
2. Run `python3 -m http.server 8000`.
3. Open http://localhost:8000 in a browser.
4. Press Control+C in the terminal to stop.
