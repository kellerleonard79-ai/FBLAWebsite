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
  bookkeeping.html    Accounts, money in, and money out
  committees.html     Who is on each committee
  homecoming-court.html  Admins run the homecoming vote here
  homecoming-vote.html   Students vote here on the voting laptop, without logging in
  members.html        Member list, and approving sign-ups
  meetings.html       Meetings, agendas, QR code check-in, and attendance
  check-in.html       The QR code at a meeting opens this
  profile.html        A member's own details, and managing one member
  sources.html        Sources and credits
  about.html          About SGA, officers, committees, and contact details
  edit-site.html      Admins change the public pages here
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
  home.js             Announcements and calendar on the home page
  newsletter.js       Newsletter form on the home page
  about.js            About page
  site-settings.js    Loads the settings from the Edit Site page
  edit-site.js        Edit Site page: checks permission and loads each part
  edit-site-announcements.js   Announcement cards and pop-up form
  edit-site-settings.js        Sign-ups, About text, calendar, and contact forms
  edit-site-constitution.js    Uploads the constitution file
  edit-site-newsletter.js      Newsletter list and CSV file
  edit-site-delete.js          Asks before deleting an announcement or email
  archives.js         Archives page: loads the items and opens files
  archive-list.js     Archives cards, search, and filters
  archive-form.js     Archives pop-up form to add or edit an item
  archive-save.js     Saves an archive item and uploads its file
  archive-delete.js   Asks before deleting an archive item
  bookkeeping.js      Bookkeeping page: checks permission and reloads after changes
  bookkeeping-accounts.js      Account cards and balances
  bookkeeping-transactions.js  Table of one account's transactions
  bookkeeping-csv.js           Saves the transactions as a CSV file
  bookkeeping-forms.js         Pop-up forms for accounts and transactions
  bookkeeping-delete.js        Asks before deleting an account or transaction
  committees.js       Committees page: loads the committees
  committee-list.js   Committees cards
  committee-form.js   Committees pop-up form to add or edit a committee
  committee-roster.js   Pop-up that shows who is on one committee
  committee-members.js  Adds and removes members, and chooses the chair
  committee-delete.js   Asks before deleting a committee
  meetings.js         Meetings page: loads the meetings
  meeting-helpers.js    Small jobs that the other meeting files share
  meeting-list.js       Meeting cards
  meeting-form.js       Pop-up form to add or edit a meeting
  meeting-agenda.js     One meeting's agenda, and moving its items
  meeting-agenda-form.js  Pop-up form to add or edit an agenda item
  meeting-attendance.js   Who is at one meeting, and the quorum
  meeting-check-in.js   Opens and closes check-in, and shows the QR code
  meeting-mark.js       Pop-up form to mark someone present or absent
  meeting-delete.js     Asks before deleting a meeting or agenda item
  check-in.js         Check-in page: checks in whoever scanned the QR code
  homecoming-court.js   Homecoming Court page: checks permission and loads everything
  court-voting.js       Opens and closes voting, and shows the voting code
  court-candidates.js   Homecoming candidate cards
  court-candidate-form.js  Pop-up form to add or edit a candidate
  court-results.js      Homecoming results, and which numbers voted
  court-confirm.js      Asks before removing a candidate or clearing the votes
  homecoming-vote.js    Voting page: the voting code, the steps, and saving a vote
  court-ballot.js       Fills in the names on the voting page
  members.js          Members page: loads the members
  member-list.js      Members tables, search, and filters
  member-approve.js   Pop-up form to approve a sign-up
  member-export.js    Downloads the members as a CSV file
  member-delete.js    Asks before deleting an account, on both member pages
  member-actions.js   Saves changes to other people's accounts
  profile.js          Profile page: loads one member's details
  profile-shirt.js    Saves your own shirt size
  profile-edit.js     Pop-up form to change a member's details
  profile-password.js Sends a reset email, or sets a temporary password
supabase/             Database, file storage rules, login function, function for
                      setting passwords and deleting accounts, made-up
                      members, archive items, and committees, and tests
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
members, archive items, and committees back. If uploading a file then fails, run
`supabase stop`, then `supabase start`.

## Run the tests

Start the local Supabase first.

1. Run `supabase test db --local` to test the access rules.
2. Run `node --test supabase/tests/*.test.js` to test login, file storage, and managing accounts.
