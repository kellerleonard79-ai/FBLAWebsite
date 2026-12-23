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
  join.html           Sign up for an account
  login.html          Log in, or ask for a password reset email
  reset-password.html Choose a new password from the email link
css/
  base.css            Colors, fonts, headings, links, and focus
  layout.css          Header, sidebar, main area, footer, and phone layout
  components.css      Buttons, cards, forms, tables, messages, and pop-ups
js/
  site-config.js      Our school's name, colors, and images
  site-config.example.js  The same file for a made-up school
  layout.js           Adds the title, colors, banner, menu, and footer
  forms.js            Checks fields, shows messages, and stops double presses
  dialogs.js          Opens pop-ups
  supabase.js         Connects to Supabase
  permissions.js      Who is signed in, and which pages and links they see
  login.js            Login page
  forgot-password.js  "Forgot password?" pop-up on the login page
  reset-password.js   Choose a new password page
  join.js             Join page
  archives.js         Archives page: loads the items and opens files
  archive-list.js     Archives cards, search, and filters
  archive-form.js     Archives pop-up form to add or edit an item
  archive-save.js     Saves an archive item and uploads its file
  archive-delete.js   Asks before deleting an archive item
supabase/             Database, file storage rules, login function, made-up
                      members and archive items, and tests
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

Use port 8000, because the email links only work there.

## Test accounts locally

On your own computer, the site uses a local copy of Supabase, never the live
one. You need Colima, Docker, and the Supabase CLI.

1. Run `colima start`, then `supabase start`.
2. Run the site as shown above, and open http://localhost:8000/pages/login.html.
3. Log in as a made-up member from `supabase/seed.sql`, such as `900005`.
   Everyone's password is `test-password`.
4. Read the emails the site sends at http://localhost:54324. None are really sent.
5. Run `supabase stop`, then `colima stop` when you are done.

After someone adds a new file to `supabase/migrations/`, run
`supabase db reset --local`. This erases your local changes and puts the made-up
members and archive items back. If uploading a file then fails, run
`supabase stop`, then `supabase start`.

## Run the tests

Start the local Supabase first.

1. Run `supabase test db --local` to test the access rules.
2. Run `node --test supabase/tests/*.test.js` to test login and file storage.
