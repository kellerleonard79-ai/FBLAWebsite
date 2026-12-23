# FBLAWebsite

The Pensacola High School SGA website, built for FBLA Website Coding &
Development, written in plain HTML, CSS, and JavaScript. Supabase is the
backend, and Cloudflare Pages hosts the site.

## Folder layout

```text
index.html            Home page
404.html              Shown when an address does not exist
pages/                Other pages
  dashboard.html      Dashboard home, with sample cards
  style-guide.html    Every shared design part, to copy from
  archives.html       Shared files and links
  sources.html        Sources and credits
css/
  base.css            Colors, fonts, headings, links, and focus
  layout.css          Header, sidebar, main area, footer, and phone layout
  components.css      Buttons, cards, forms, tables, messages, and pop-ups
js/
  site-config.js      Our school's name, colors, and images
  site-config.example.js  The same file for a made-up school
  layout.js           Adds the title, colors, banner, menu, and footer
  dialogs.js          Opens pop-ups
  supabase.js         Connects to Supabase
  login.js            Logging in and out
  permissions.js      What each role can see and do
  archives.js         Archives page
supabase/migrations/  Database setup files
assets/images/        Pictures (example/ is for the made-up school)
assets/fonts/         Fonts and their licenses
vendor/               Code from other people, saved so it works offline
```

## Run the site locally

You need Python 3.

1. Open a terminal in this folder.
2. Run `python3 -m http.server 8000`.
3. Open http://localhost:8000 in a browser.
4. Press Control+C in the terminal to stop.
