// Finds out who is logged in, and decides if they may see this dashboard page.
// This only controls what shows on the screen. The database enforces the rules.
//
// A dashboard page's own script can use the member like this:
//   const member = await memberReady;
//   if (member && member.permissions.includes("upload_archives")) { ... }
// It is null when nobody is logged in, when the member is still pending, or
// when the member could not be loaded.
//
// member.oldTerms lists the positions they had in the last 4 weeks. See old_terms in
// supabase/migrations/012_officer_terms.sql.
// member.hasHandoff is true for a new officer who took over a position. See has_handoff
// in supabase/migrations/015_officer_handoffs.sql.

// Follows the same rules as has_permission in the database.
function listPermissions(member) {
  if (member.status !== "active") {
    return [];
  }

  const fromRole = member.roles.permissions;
  const fromPosition = member.positions ? member.positions.extra_permissions : [];
  const fromAdviser = member.is_adviser ? ["view_voter_list", "manage_bookkeeping"] : [];
  return [...fromRole, ...fromPosition, ...fromAdviser];
}

// Officers can still see their old pages for 4 weeks after their term ends.
async function loadOldTerms() {
  const { data, error } = await database.rpc("old_terms");
  if (error) {
    throw error;
  }
  return data;
}

async function loadHasHandoff() {
  const { data, error } = await database.rpc("has_handoff");
  if (error) {
    throw error;
  }
  return data;
}

async function getMember() {
  const { data } = await database.auth.getSession();
  if (!data.session) {
    return null;
  }

  const { data: member, error } = await database
    .from("members")
    .select("*, roles(permissions, rank), positions(extra_permissions)")
    .eq("id", data.session.user.id)
    .maybeSingle();
  if (error) {
    throw error;
  }

  // The account was deleted, so forget it on this device too.
  if (!member) {
    await database.auth.signOut({ scope: "local" });
    return null;
  }

  member.permissions = listPermissions(member);
  member.oldTerms = await loadOldTerms();
  member.hasHandoff = await loadHasHandoff();
  return member;
}

function goToLogin() {
  // js/login.js sends the member back to this page afterward.
  sessionStorage.setItem("returnTo", location.pathname + location.search);
  location.replace("/pages/login.html");
}

// Replaces everything on the page, so nothing else can be seen or used.
// innerHTML is safe here because we wrote all of the text ourselves.
function showOnly(content) {
  const main = document.querySelector("#main-content");
  main.innerHTML = content;
  // The heading may be new, such as "Waiting for approval". An error has no heading.
  const heading = main.querySelector("h1");
  if (heading) {
    setTitle(heading.textContent);
  }
}

// Tells someone who is logged in why they cannot use the dashboard.
function showNotActive(member) {
  if (member.status === "graduated") {
    showOnly(`<h1 class="page-title">You have graduated</h1>
      <p role="status">Your account can no longer use the dashboard. If this is a
      mistake, ask an admin to fix it.</p>`);
  } else {
    showOnly(`<h1 class="page-title">Waiting for approval</h1>
      <p role="status">Your account is waiting for approval. An admin must approve
      it before you can use the dashboard.</p>`);
  }
  showDashboardPage([]);
}

// Returns the member if they may use the page, or null if they may not.
async function openDashboardPage() {
  let member;

  try {
    member = await getMember();
  } catch (error) {
    console.error(error);
    showOnly(`<p class="message message-error" role="alert">Error: this page could
      not load. Check your internet and try again.</p>`);
    showDashboardPage([]);
    return null;
  }

  if (!member) {
    goToLogin();
    return null;
  }

  if (member.status !== "active") {
    showNotActive(member);
    return null;
  }

  showDashboardPage(findUsableLinks(member));
  return member;
}

const memberReady = openDashboardPage();
