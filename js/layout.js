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

const dashboardLinks = [
  { text: "Dashboard", address: "/pages/dashboard.html" },
  { text: "Archives", address: "/pages/archives.html" },
  { text: "Member Directory", address: "/pages/members.html" },
  { text: "Committees", address: "/pages/committees.html" },
  { text: "Assignments", address: "/pages/assignments.html" },
  { text: "Meetings", address: "/pages/meetings.html" },
  { text: "Elections", address: "/pages/elections.html" },
  { text: "Homecoming Court", address: "/pages/homecoming-court.html" },
  { text: "Bookkeeping", address: "/pages/bookkeeping.html" },
  { text: "Edit Site", address: "/pages/edit-site.html" },
  { text: "My Profile", address: "/pages/profile.html" },
  // Only goes to the home page for now. Signing out needs the login code.
  { text: "Sign Out", address: "/" },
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

// Pages hold only their own name, such as "Archives".
function addTitle() {
  document.title = `${document.title} | ${siteConfig.shortName}`;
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
  const isDashboard = document.body.classList.contains("dashboard-page");
  const links = isDashboard ? dashboardLinks : publicLinks;

  document.querySelector("#site-header").innerHTML = `
    <a class="logo" href="/"
      aria-label="${siteConfig.schoolName} ${siteConfig.sgaName} home page">
      ${makeImage(siteConfig.images.logo, "logo-full")}
      ${makeImage(siteConfig.images.crest, "logo-crest")}
    </a>
    <button class="menu-button button button-secondary" type="button"
      aria-expanded="false" aria-controls="menu">Menu</button>
    <nav id="menu" aria-label="Main">${makeList(links)}</nav>
  `;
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

addTitle();
addFavicon();
addColors();
addBanner();
addMenu();
addFooter();
setUpMenuButton();
