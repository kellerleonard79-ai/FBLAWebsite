// Starts the members page: checks permission and loads the members.
// The rest is in member-list.js, member-approve.js, member-export.js,
// member-delete.js, and member-actions.js.

const membersMessage = document.querySelector("#members-message");

// The other member files use these two.
let currentMember = null;
let members = [];

// This only decides what to show. The database decides what anyone can read.
function isAdmin() {
  return currentMember.role === "Admin";
}

// Admins read whole rows. Everyone else may only have these three columns, so
// they use a database function that returns nothing more.
function requestMembers() {
  if (isAdmin()) {
    return database.from("members").select("*").order("full_name");
  }
  return database
    .rpc("member_directory")
    .select("full_name, grade, position:member_position")
    .order("full_name");
}

async function loadMembers() {
  const { data, error } = await requestMembers();
  if (error) {
    showMessage(membersMessage, "error",
      "Error: the members could not load. Check your internet and reload the page.");
    return;
  }

  members = data;
  showPositionChoices();
  showMembers();
  showWaiting();
}

// Loads the members again after one was approved or rejected.
async function showChanges(messageText) {
  showMessage(membersMessage, "success", messageText);
  await loadMembers();
  // The button that was pressed is gone, so move keyboard focus to the top.
  document.querySelector("#main-content").focus();
}

// js/member-delete.js calls this.
function showDeleted(member) {
  return showChanges(`Success: the sign-up from ${member.full_name} was rejected.`);
}

async function startMembers() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  if (!currentMember.permissions.includes("view_directory")) {
    showOnly(`<h1 class="page-title">Member Directory</h1>
      <p role="status">Your role cannot use the member directory.</p>`);
    return;
  }

  if (isAdmin()) {
    document.querySelectorAll(".admin-only").forEach((part) => part.hidden = false);
  }
  await loadMembers();
}

startMembers();
