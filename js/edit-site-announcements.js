// Shows the announcements, and has the pop-up form that adds or edits one.

const announcementsMessage = document.querySelector("#announcements-message");
const announcementDialog = document.querySelector("#announcement-dialog");
const announcementForm = document.querySelector("#announcement-form");
const announcementMessage = document.querySelector("#announcement-message");
const titleField = document.querySelector("#announcement-title");
const bodyField = document.querySelector("#announcement-body");
const statusField = document.querySelector("#announcement-status");

// The announcement being edited. It is null while adding a new one.
let editedAnnouncement = null;

// ---------- Cards ----------

// Such as "Jan 31, 2026". "time" also has the hour, so this is not the same as formatDate
// in js/page-helpers.js.
function formatShortDate(time) {
  return new Date(time).toLocaleDateString("en-US", { dateStyle: "medium" });
}

function makeAnnouncementCard(announcement) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", announcement.title);

  const status = addText(addText(card, "p", ""), "span", "Hidden");
  status.className = "label";
  if (announcement.is_published) {
    status.textContent = "Published";
    status.className = "label label-success";
  }

  // Keeps the line breaks that the admin typed.
  addText(card, "p", announcement.body).style.whiteSpace = "pre-line";

  // The name is empty if the person deleted their account.
  const writer = announcement.added_by_name || "a former member";
  addText(card, "p", `Written by ${writer} on ${formatShortDate(announcement.added_at)}`);
  if (announcement.published_at) {
    addText(card, "p", `First published on ${formatShortDate(announcement.published_at)}`);
  }

  const buttons = addText(card, "div", "");
  buttons.className = "button-row";
  addButton(buttons, "Edit", announcement.title,
    (button) => openAnnouncementForm(announcement, button));
  addButton(buttons, "Delete", announcement.title,
    (button) => askToDeleteAnnouncement(announcement, button));
  return card;
}

async function loadAnnouncements() {
  const { data, error } = await database
    .from("announcements")
    .select("*, added_by_name")
    .order("added_at", { ascending: false });
  if (error) {
    showMessage(announcementsMessage, "error",
      "Error: the announcements could not load. Check your internet and reload the page.");
    return;
  }

  document.querySelector("#announcement-list").replaceChildren(...data.map(makeAnnouncementCard));
  document.querySelector("#announcement-count").textContent =
    data.length === 0 ? "There are no announcements yet." : `Announcements: ${data.length}`;
}

async function showAnnouncementChanges(text) {
  showMessage(announcementsMessage, "success", text);
  await loadAnnouncements();
  focusHeading(document.querySelector("#announcements-title"), announcementsMessage);
}

// ---------- Form ----------

function prepareAnnouncementForm(announcement) {
  editedAnnouncement = announcement;
  resetForm(announcementForm, announcementMessage);
  document.querySelector("#announcement-dialog-title").textContent =
    announcement ? "Edit announcement" : "Add an announcement";

  if (announcement) {
    titleField.value = announcement.title;
    bodyField.value = announcement.body;
    statusField.value = announcement.is_published ? "published" : "hidden";
  }
}

function openAnnouncementForm(announcement, button) {
  prepareAnnouncementForm(announcement);
  button.dataset.opens = "announcement-dialog";
  openDialog(button);
}

async function saveAnnouncement() {
  const row = {
    title: titleField.value.trim(),
    body: bodyField.value.trim(),
    is_published: statusField.value === "published",
  };
  const { error } = await saveRow("announcements", row, editedAnnouncement);
  if (error) {
    showMessage(announcementMessage, "error",
      "Error: this announcement was not saved. Check your internet and try again. If it " +
      "still does not work, reload the page.");
    return false;
  }

  announcementDialog.close();
  await showAnnouncementChanges(row.is_published
    ? "Success: the announcement was saved. Everyone can read it on the home page."
    : "Success: the announcement was saved. It is hidden, so only admins can read it.");
  return false;
}

// ---------- Setup ----------

setUpForm(announcementForm, announcementMessage, saveAnnouncement);
setUpClosing(announcementDialog, document.querySelector("#announcement-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-announcement")
  .addEventListener("click", () => prepareAnnouncementForm(null));
