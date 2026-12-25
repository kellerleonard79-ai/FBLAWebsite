// Shows the agenda of one meeting, and moves its items up and down.
// js/meeting-agenda-form.js adds and edits the items, and js/meeting-links.js shows
// the archive items linked to them.

const agendaSection = document.querySelector("#agenda-section");
const agendaTitle = document.querySelector("#agenda-title");
const agendaMessage = document.querySelector("#agenda-message");

// The order of a meeting. The database only accepts these names.
const sectionNames = ["Opening", "Announcements", "Reports", "Unfinished Business",
  "New Business", "Open Floor", "Adjournment"];

// The id of the meeting whose agenda is showing, or null.
let agendaMeetingId = null;
let agendaItems = [];

// ---------- Showing the agenda ----------

function addMoveButtons(buttons, item, itemsInSection) {
  const upButton = addButton(buttons, "Move up", item.content, () => moveItem(item, true));
  upButton.id = `up-${item.id}`;
  upButton.disabled = item === itemsInSection[0];

  const downButton = addButton(buttons, "Move down", item.content, () => moveItem(item, false));
  downButton.id = `down-${item.id}`;
  downButton.disabled = item === itemsInSection.at(-1);
}

function makeAgendaRow(item, itemsInSection) {
  const row = document.createElement("li");
  const line = addText(row, "p", `${item.content} `);
  addText(line, "span", item.status).className = "label";
  if (item.notes) {
    // Keeps the new lines that the officer typed.
    addText(row, "p", `Notes: ${item.notes}`).style.whiteSpace = "pre-wrap";
  }
  addArchiveItems(row, item);

  if (can("edit_agendas")) {
    const buttons = addText(row, "div", "");
    buttons.className = "button-row";
    buttons.style.marginBottom = "1rem";
    addMoveButtons(buttons, item, itemsInSection);
    addButton(buttons, "Edit", item.content, (button) => openItemForm(item, button));
    // js/meeting-links-form.js uses this id to find the button again.
    addButton(buttons, "Archive items", item.content, () => openLinks(item)).id = `links-${item.id}`;
    addButton(buttons, "Delete", item.content, (button) => askToDeleteAgendaItem(item, button));
  }
  return row;
}

// Sections with no items are left out.
function makeAgendaCards() {
  const cards = [];
  sectionNames.forEach(function (name) {
    const itemsInSection = agendaItems.filter((item) => item.section === name);
    if (itemsInSection.length === 0) {
      return;
    }

    const card = document.createElement("div");
    card.className = "card";
    card.style.marginBottom = "1rem";
    addText(card, "h3", name);
    const list = addText(card, "ol", "");
    itemsInSection.forEach((item) => list.append(makeAgendaRow(item, itemsInSection)));
    cards.push(card);
  });
  return cards;
}

function showAgenda() {
  document.querySelector("#agenda-list").replaceChildren(...makeAgendaCards());
  document.querySelector("#agenda-count").textContent = agendaItems.length === 0
    ? "This meeting has no agenda yet."
    : `Agenda items: ${agendaItems.length}`;
}

// ---------- Loading ----------

// Returns true if it worked.
async function loadAgenda() {
  const meetingId = agendaMeetingId;
  const { data, error } = await database
    .from("agenda_items")
    .select("*, archive_items(id, title, lowest_role, file_path, link, roles(rank))")
    .eq("meeting_id", meetingId)
    .order("sort_order")
    .order("title", { referencedTable: "archive_items" });

  // Someone may have opened a different agenda while this one was loading.
  if (meetingId !== agendaMeetingId) {
    return false;
  }
  if (error) {
    showMessage(agendaMessage, "error",
      "Error: the agenda could not load. Check your internet and reload the page.");
    document.querySelector("#agenda-count").textContent = "";
    return false;
  }
  agendaItems = data;
  showAgenda();
  return true;
}

// Runs when someone presses "Agenda" on a meeting's card.
async function openAgenda(meeting) {
  closeAttendance();
  agendaMeetingId = meeting.id;
  clearMessage(agendaMessage);
  document.querySelector("#agenda-list").replaceChildren();
  document.querySelector("#agenda-count").textContent = "Loading the agenda.";
  agendaTitle.textContent = `Agenda: ${describeMeeting(meeting)}`;
  agendaSection.hidden = false;
  // The agenda is below the cards, so take everyone there.
  agendaTitle.focus();
  await loadAgenda();
}

function closeAgenda() {
  agendaMeetingId = null;
  agendaSection.hidden = true;
}

// The meeting may have a new name, or be gone, after a save or delete.
async function refreshAgenda() {
  if (!agendaMeetingId) {
    return;
  }

  const meeting = meetings.find((one) => one.id === agendaMeetingId);
  if (!meeting) {
    closeAgenda();
    return;
  }
  agendaTitle.textContent = `Agenda: ${describeMeeting(meeting)}`;
  await loadAgenda();
}

// Loads the agenda again after an item was saved or deleted.
async function showAgendaChanges(text) {
  showMessage(agendaMessage, "success", text);
  await loadAgenda();
  focusHeading(agendaTitle, agendaMessage);
}

// ---------- Moving items ----------

// True during a move. Until it ends, the move buttons do nothing, so two moves
// cannot get mixed up.
let isMoving = false;

// An item that reaches the top or bottom has one button turned off, and it cannot
// have keyboard focus. The other one can, unless someone else just deleted the item.
function focusMoveButton(item, moveUp) {
  const buttons = [
    document.getElementById(`up-${item.id}`), document.getElementById(`down-${item.id}`),
  ];
  if (!moveUp) {
    buttons.reverse();
  }
  const button = buttons.find((one) => one && !one.disabled);
  (button || agendaTitle).focus();
}

async function moveItem(item, moveUp) {
  if (isMoving) {
    return;
  }
  isMoving = true;
  clearMessage(agendaMessage);

  const { error } = await database.rpc("move_agenda_item", { item_id: item.id, move_up: moveUp });
  if (error) {
    showMessage(agendaMessage, "error", saveErrorText);
  } else {
    await loadAgenda();
    focusMoveButton(item, moveUp);
    // Last, because moving focus can scroll the message off the screen.
    showMessage(agendaMessage, "success",
      `Success: "${item.content}" moved ${moveUp ? "up" : "down"}.`);
  }
  isMoving = false;
}
