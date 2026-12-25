// Adds the shared parts of each page, so they are written only once: the title,
// colors, banner, menu, and footer. js/site-config.js holds the school's details.

const publicLinks = [
  { text: "Home", address: "/" },
  { text: "About", address: "/pages/about.html" },
  { text: "Candidates", address: "/pages/candidates.html" },
  { text: "Join", address: "/pages/join.html" },
  { text: "Sources", address: "/pages/sources.html" },
  { text: "Login", address: "/pages/login.html" },
];

// Someone who is logged in does not need Join or Login.
const loggedInLinks = [
  ...publicLinks.filter((link) => !["Join", "Login"].includes(link.text)),
  { text: "Dashboard", address: "/pages/dashboard.html" },
];

// A link with a permission shows only to members who have it. The other links
// show to every approved member. Someone whose officer term just ended still sees the
// links for that term.
const dashboardLinks = [
  { text: "Home", address: "/" },
  { text: "Dashboard", address: "/pages/dashboard.html" },
  { text: "Archives", address: "/pages/archives.html", permission: "view_archives" },
  { text: "Member Directory", address: "/pages/members.html", permission: "view_directory" },
  { text: "Committees", address: "/pages/committees.html", permission: "view_directory" },
  { text: "Assignments", address: "/pages/assignments.html" },
  { text: "Meetings", address: "/pages/meetings.html", permission: "view_meetings" },
  { text: "Apply and Vote", address: "/pages/vote.html", permission: "view_meetings" },
  { text: "Elections", address: "/pages/elections.html", permission: "manage_elections" },
  // Homecoming Court has no permission of its own. Only admins manage it.
  { text: "Homecoming Court", address: "/pages/homecoming-court.html", adminOnly: true },
  { text: "Bookkeeping", address: "/pages/bookkeeping.html", permission: "view_bookkeeping" },
  { text: "SGA Accounts", address: "/pages/accounts.html", officersOnly: true },
  { text: "Job Guides", address: "/pages/job-guides.html", officersOnly: true },
  { text: "Officer Handoff", address: "/pages/handoff.html", handoffOnly: true },
  { text: "Edit Site", address: "/pages/edit-site.html", permission: "edit_site" },
  { text: "My Profile", address: "/pages/profile.html" },
];

// Cloudflare Pages removes ".html" and "index" from addresses, so we remove
// them too before checking which page is open.
function cleanAddress(address) {
  return address.replace(".html", "").replace("/index", "/");
}

function makeLink(link) {
  const isOpen = cleanAddress(link.address) === cleanAddress(location.pathname);
  // aria-current tells screen readers which page is open. The CSS uses it too.
  const current = isOpen ? 'aria-current="page"' : "";
  return `<li><a href="${link.address}" ${current}>${link.text}</a></li>`;
}

function makeList(links) {
  return `<ul>${links.map(makeLink).join("")}</ul>`;
}

function makeImage(image, className) {
  return `<img class="${className}" src="${image.path}" alt="${image.description}"
    width="${image.width}" height="${image.height}">`;
}

// "name" is the heading of the page, such as "Archives".
function setTitle(name) {
  document.title = `${name} | ${siteConfig.shortName}`;
}

function addFavicon() {
  const icon = document.createElement("link");
  icon.rel = "icon";
  icon.href = siteConfig.images.favicon.path;
  document.head.append(icon);
}

// Fills in the color variables that the CSS files use.
function addColors() {
  const style = document.documentElement.style;
  style.setProperty("--main-color", siteConfig.colors.main);
  style.setProperty("--main-dark", siteConfig.colors.dark);
  style.setProperty("--main-light", siteConfig.colors.light);
}

// innerHTML is safe in this file because we wrote all of the text ourselves.
// Never use it to show text that a member typed.

// Only the home page has a banner. It is the main heading of that page.
function addBanner() {
  const banner = document.querySelector("#site-banner");
  if (banner) {
    banner.innerHTML = `<h1>${makeImage(siteConfig.images.banner, "banner-image")}</h1>`;
  }
}

function addMenu() {
  // A dashboard menu starts empty, so a link the member cannot use never shows.
  // showDashboardPage fills it in.
  const isDashboard = document.body.classList.contains("dashboard-page");
  const links = isDashboard ? "" : makeList(publicLinks);

  document.querySelector("#site-header").innerHTML = `
    <a class="logo" href="/"
      aria-label="${siteConfig.schoolName} ${siteConfig.sgaName} home page">
      ${makeImage(siteConfig.images.logo, "logo-full")}
      ${makeImage(siteConfig.images.crest, "logo-crest")}
    </a>
    <button class="menu-button button button-secondary" type="button"
      aria-expanded="false" aria-controls="menu">Menu</button>
    <nav id="menu" aria-label="Main">${links}</nav>
  `;
}

function canUseLink(link, member) {
  if (link.adminOnly) {
    return member.role === "Admin";
  }
  if (link.officersOnly) {
    const officerRoles = ["Class Officer", "Executive Officer", "Admin"];
    return officerRoles.includes(member.role) || member.oldTerms.length > 0;
  }
  // New officers, old officers, and admins. The adviser has the Admin role.
  if (link.handoffOnly) {
    return member.role === "Admin" || member.hasHandoff || member.oldTerms.length > 0;
  }
  return !link.permission ||
    member.permissions.includes(link.permission) ||
    member.oldTerms.some((term) => term.permissions.includes(link.permission));
}

function findUsableLinks(member) {
  return dashboardLinks.filter((link) => canUseLink(link, member));
}

async function logOut() {
  // "local" logs out this device only, and it works without internet.
  await database.auth.signOut({ scope: "local" });
  location.replace("/");
}

function showLoggedInFooter() {
  document.querySelector("#site-footer nav").innerHTML = makeList(loggedInLinks);
}

// js/permissions.js calls this once it knows who is logged in.
function showDashboardPage(links) {
  const menu = document.querySelector("#menu");
  menu.innerHTML = `
    ${makeList(links)}
    <button class="log-out" type="button">Log Out</button>
  `;
  menu.querySelector(".log-out").addEventListener("click", logOut);
  showLoggedInFooter();

  // The CSS hides the page until it has this class.
  document.body.classList.add("ready");
}

function addFooter() {
  const year = new Date().getFullYear();

  document.querySelector("#site-footer").innerHTML = `
    ${makeImage(siteConfig.images.footerLogo, "footer-logo")}
    <nav aria-label="Footer">${makeList(publicLinks)}</nav>
    <p>&copy; ${year} ${siteConfig.schoolName} ${siteConfig.sgaName}</p>
  `;
}

// On phones, this button opens and closes the menu.
function setUpMenuButton() {
  const header = document.querySelector("#site-header");
  const button = document.querySelector(".menu-button");

  button.addEventListener("click", function () {
    const isOpen = button.getAttribute("aria-expanded") === "true";
    button.setAttribute("aria-expanded", !isOpen);
  });

  header.addEventListener("keydown", function (event) {
    const isOpen = button.getAttribute("aria-expanded") === "true";
    if (event.key === "Escape" && isOpen) {
      button.setAttribute("aria-expanded", false);
      button.focus();
    }
  });
}

// Each page's file holds only its own name.
setTitle(document.title);
addFavicon();
addColors();
addBanner();
addMenu();
addFooter();
setUpMenuButton();
