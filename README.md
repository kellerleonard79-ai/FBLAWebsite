# FBLAWebsite

The Pensacola High School SGA website, built for FBLA Website Coding &
Development, written in plain HTML, CSS, and JavaScript. Supabase is the
backend, and Cloudflare Pages hosts the site.

## Folder layout

```text
index.html            Home page
404.html              Shown when an address does not exist
pages/                Other pages
  dashboard.html      Your next meeting, tasks, committees, dues, and the calendar
  style-guide.html    Every shared design part, to copy from
  accounts.html       SGA's accounts, such as Instagram, and how to get into them
  archives.html       Shared files and links
  assignments.html    Tasks for members, and the work they turn in
  bookkeeping.html    Accounts, money in, and money out
  candidates.html     Who is running in the election, for everyone
  committees.html     Who is on each committee
  elections.html      Admins run an election here
  handoff.html        First steps for new officers, and what old officers leave behind
  homecoming-court.html  Admins run the homecoming vote here
  homecoming-vote.html   Students vote here on the voting laptop, without logging in
  job-guides.html     What each officer writes down for the next one
  members.html        Member list, and approving sign-ups
  meetings.html       Meetings, agendas, QR code check-in, and attendance
  check-in.html       The QR code at a meeting opens this
  profile.html        A member's own details, and managing one member
  sources.html        Sources and credits
  about.html          About SGA, officers, committees, and contact details
  edit-site.html      Admins change the public pages here
  join.html           Sign up for an account
  login.html          Log in, or ask for a password reset email
  vote.html           Members apply for a position, book an interview, and vote
  reset-password.html Choose a new password from the email link
css/
  base.css            Colors, fonts, headings, links, and focus
  layout.css          Header, sidebar, main area, footer, and phone layout
  components.css      Buttons, cards, forms, tables, messages, pop-ups, and printing
js/
  site-config.js      Our school's name, colors, and images
  site-config.example.js  The same file for a made-up school
  layout.js           Adds the title, colors, banner, menu, and footer
  forms.js            Checks fields, shows messages, and stops double presses
  dialogs.js          Opens and closes pop-ups
  page-helpers.js     Small jobs that many pages share, such as dates and buttons
  delete-dialog.js    The "are you sure?" pop-up before deleting something
  confirm-dialog.js   The same for other big changes, such as opening voting
  files.js            Checks and opens uploaded files
  csv.js              Saves a table as a CSV file
  supabase.js         Connects to Supabase
  public-menu.js      Shows Dashboard instead of Login to someone who is logged in
  permissions.js      Who is logged in, and which pages and links they see
  old-access.js       Tells old officers the last day they can see their old pages
  login.js            Login page
  forgot-password.js  "Forgot password?" pop-up on the login page
  reset-password.js   Choose a new password page
  join.js             Join page
  dashboard.js        Dashboard cards
  home.js             Announcements on the home page
  calendar.js         Calendar on the home page and the dashboard
  newsletter.js       Newsletter form on the home page
  about.js            About page
  site-settings.js    Loads the settings from the Edit Site page
  edit-site.js        Edit Site page: checks permission and loads each part
  edit-site-announcements.js   Announcement cards and pop-up form
  edit-site-settings.js        Sign-ups, About text, calendar, and contact forms
  edit-site-constitution.js    Uploads the constitution file
  edit-site-newsletter.js      Newsletter list and CSV file
  edit-site-delete.js          Asks before deleting an announcement or email
  sga-accounts.js     SGA Accounts page: checks who may use it and loads the accounts
  sga-account-list.js     SGA account cards
  sga-account-form.js     Pop-up form to add or edit an SGA account
  sga-account-delete.js   Asks before taking an SGA account off the list
  archives.js         Archives page: loads the items and opens files
  archive-list.js     Archives cards, search, and filters
  archive-form.js     Archives pop-up form to add or edit an item
  archive-save.js     Saves an archive item and uploads its file
  archive-delete.js   Asks before deleting an archive item
  assignments.js      Assignments page: loads the tasks
  assignment-list.js      Task cards, and which tasks are finished or overdue
  assignment-details.js   Who is on one task, their work, and opening files
  assignment-people.js    Picks people by name, committee, or grade
  assignment-form.js      Pop-up form to add or edit a task
  assignment-work.js      Pop-up form to turn in text or a file
  assignment-delete.js    Asks before deleting a task or someone's work
  job-guides.js       Job Guides page: checks who may use it and shows one guide
  job-guide-list.js   The four parts of a guide, and its entries
  job-guide-form.js   Pop-up form to add or edit an entry
  handoff.js          Officer Handoff page: shows the parts a person can use
  handoff-helpers.js      Loads the handoffs, and counts the steps left
  handoff-steps.js        The new officer's steps, and marking them done
  handoff-step-details.js   What is inside each step
  handoff-old-officer.js  "Before you go" list for old officers
  handoff-admin.js        Every handoff this school year, for admins
  handoff-start.js        Form to start a handoff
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
  meeting-list.js       Meeting cards
  meeting-form.js       Pop-up form to add or edit a meeting
  meeting-agenda.js     One meeting's agenda, and moving its items
  meeting-agenda-form.js  Pop-up form to add or edit an agenda item
  meeting-links.js      Shows and opens the archive items on an agenda
  meeting-links-form.js   Pop-up that links archive items to an agenda item
  meeting-attendance.js   Who is at one meeting, and the quorum
  meeting-check-in.js   Opens and closes check-in, and shows the QR code
  meeting-mark.js       Pop-up form to mark someone present or absent
  meeting-delete.js     Asks before deleting a meeting or agenda item
  check-in.js         Check-in page: checks in whoever scanned the QR code
  elections.js        Elections page: checks permission and loads one election
  election-helpers.js     Small jobs that the election, vote, and candidate files share
  election-details.js     One election's details, and opening and closing its voting
  election-form.js        Pop-up form to add or edit an election
  election-races.js       Race cards, and the pop-up form to add or edit a race
  election-candidates.js  Candidates in each race, and approving or rejecting them
  election-score.js       Pop-up form for an interview score
  election-interviews.js  Interview times, and the pop-up form to add one
  election-results.js     Votes, winners, and who voted
  candidates.js       Candidates page
  vote.js             Apply and Vote page: shows the parts a member can use
  vote-application.js     Applying for a position, and uploading the endorsement
  vote-interview.js       Booking an interview time
  vote-ballot.js          The ballot, checking the choices, and sending the vote
  homecoming-court.js   Homecoming Court page: checks permission and loads everything
  court-voting.js       Opens and closes voting, and shows the voting code
  court-candidates.js   Homecoming candidate cards
  court-candidate-form.js  Pop-up form to add or edit a candidate
  court-results.js      Homecoming results, and which numbers voted
  homecoming-vote.js    Voting page: the voting code, the steps, and saving a vote
  court-ballot.js       Fills in the names on the voting page
  members.js          Member Directory page: loads the members
  member-list.js      Member Directory tables, search, and filters
  member-approve.js   Pop-up form to approve a sign-up
  member-export.js    Downloads the members as a CSV file
  member-delete.js    Asks before deleting an account, on both member pages
  member-actions.js   Saves changes to other people's accounts
  profile.js          Profile page: loads one member's details
  profile-shirt.js    Saves your own shirt size
  profile-attendance.js   How many meetings a member attended and missed
  profile-edit.js     Pop-up form to change a member's details
  profile-password.js Sends a reset email, or sets a temporary password
supabase/             Database, with made-up members and other test data
  migrations/         Makes the tables and access rules, one step at a time
  functions/          Logging in, setting passwords, and deleting accounts
  tests/              Tests for the access rules and the functions
  seed.sql            Made-up members and other test data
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
members and other test data back. If uploading a file then fails, run
`supabase stop`, then `supabase start`.

## Run the tests

You need Node. Start the local Supabase first.

1. Run `supabase test db --local` to test the access rules.
2. Run `node --test supabase/tests/*.test.js` to test login, file storage, and managing accounts.
