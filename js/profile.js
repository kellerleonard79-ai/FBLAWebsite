// Starts the profile page. Members see their own profile. Admins can also open
// another member's, with an address like profile.html?member=THE-ID.
// The rest is in profile-shirt.js, profile-attendance.js, profile-edit.js,
// profile-password.js, member-delete.js, and member-actions.js.

const profileMessage = document.querySelector("#profile-message");

// The other profile files use this. It is the member whose profile is open.
let shownMember = null;

// ---------- Showing the details ----------

function listDetails(member) {
  return [
    ["Name", member.full_name],
    ["Student number", member.student_number],
    ["Email", member.email],
    ["Grade", member.grade || "None"],
    ["Shirt size", member.shirt_size || "Not chosen"],
    ["Role", member.role],
    ["Position", member.position || "None"],
    ["Dues", member.dues_paid ? "Paid" : "Not paid"],
    ["Status", statusNames[member.status]],
  ];
}

function makeDetailRow([name, value]) {
  const row = document.createElement("tr");
  addText(row, "th", name).scope = "row";
  addText(row, "td", value).className = "wrap-cell";
  return row;
}

function showDetails() {
  document.querySelector("#detail-rows").replaceChildren(
    ...listDetails(shownMember).map(makeDetailRow));
}

// ---------- Loading ----------

// Returns false if the profile could not be shown.
async function loadProfile(memberId) {
  const { data, error } = await database
    .from("members")
    .select("*")
    .eq("id", memberId)
    .maybeSingle();
  if (error) {
    showMessage(profileMessage, "error",
      "Error: this profile could not load. Check your internet and reload the page.");
    return false;
  }

  // The database sends nothing when a member may not see this person.
  if (!data) {
    showMessage(profileMessage, "error",
      "Error: this profile does not exist, or you are not allowed to see it.");
    return false;
  }

  shownMember = data;
  showDetails();
  return true;
}

// Loads the profile again after a change was saved.
async function showChanges(messageText) {
  clearMessage(profileMessage);
  if (!(await loadProfile(shownMember.id))) {
    return;
  }
  // A new role or status can change which meetings count.
  await showMeetingCounts(shownMember.id);
  // Last, because the page moves while the parts above load. Safari would then leave the
  // message off the screen.
  showMessage(profileMessage, "success", messageText);
}

// js/member-delete.js calls this.
function showDeleted() {
  showOnly(`<h1 class="page-title">Account deleted</h1>
    <p role="status">The account and its details are gone.</p>
    <a class="button" href="/pages/members.html">Go to the member directory</a>`);
  document.querySelector("#main-content").focus();
}

// ---------- Choosing which parts to show ----------

function showOwnProfile() {
  document.querySelector("#own-tools").hidden = false;
  showShirtSize();
}

// Someone else's profile has their name as its heading. js/profile-edit.js uses this too.
function showNameAsTitle() {
  document.querySelector("#profile-title").textContent = shownMember.full_name;
  setTitle(shownMember.full_name);
}

async function showOtherProfile() {
  showNameAsTitle();
  // The menu marks "My Profile" as open, but this is someone else's.
  document.querySelector("#menu [aria-current]")?.removeAttribute("aria-current");
  document.querySelector("#admin-tools").hidden = false;

  // The database refuses every other change to the adviser's account.
  if (shownMember.is_adviser) {
    document.querySelector("#adviser-note").hidden = false;
    return;
  }
  document.querySelector("#change-tools").hidden = false;
  await showEditChoices();
}

async function startProfile() {
  const currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  const memberId = new URLSearchParams(location.search).get("member") || currentMember.id;
  if (!(await loadProfile(memberId))) {
    return;
  }

  document.querySelector("#details").hidden = false;
  if (memberId === currentMember.id) {
    showOwnProfile();
  } else {
    await showOtherProfile();
  }

  // Someone whose role cannot see meetings has no attendance.
  if (currentMember.permissions.includes("view_meetings")) {
    await showMeetingCounts(memberId);
  }
}

startProfile();
