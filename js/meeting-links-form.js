// The pop-up where an officer links archive items to an agenda item.
// js/meeting-links.js shows the links on the agenda.

const linksDialog = document.querySelector("#links-dialog");
const linksTitle = document.querySelector("#links-title");
const linksMessage = document.querySelector("#links-message");
const linksForm = document.querySelector("#links-form");
const linksButton = document.querySelector("#links-add");
const archiveField = document.querySelector("#new-link");

// The id of the agenda item that the pop-up is about.
let linkedItemId = null;
// Every archive item that this officer may link.
let archiveItems = [];

// ---------- Showing the links ----------

// Every load makes a new list, so this finds the agenda item in the newest one.
function findLinkedItem() {
  return agendaItems.find((item) => item.id === linkedItemId);
}

// Someone who had a higher role can still see higher items for 4 weeks after that term
// ends, but cannot link them. The database checks this too.
function canLink(archiveItem) {
  return archiveItem.roles.rank <= currentMember.roles.rank;
}

function makeLinkRow(archiveItem) {
  const row = document.createElement("li");
  // Helps the officer notice an item that some members will not see.
  addText(row, "p", `${archiveItem.title}. Lowest role: ${archiveItem.lowest_role}.`);
  if (canLink(archiveItem)) {
    const removeButton = addButton(row, "Remove", archiveItem.title, () => removeLink(archiveItem));
    removeButton.style.marginBottom = "1rem";
  }
  return row;
}

// Two items can have the same title, so the choices also say the folder.
function showArchiveChoices(linkedItems) {
  const linkedIds = linkedItems.map((archiveItem) => archiveItem.id);
  const choices = archiveItems.filter((archiveItem) => !linkedIds.includes(archiveItem.id));

  // Removes every choice except the first one, which is "Choose an item".
  archiveField.length = 1;
  choices.forEach((archiveItem) =>
    archiveField.add(new Option(`${archiveItem.title} (${archiveItem.folder})`, archiveItem.id)));
}

function showLinks() {
  const item = findLinkedItem();
  document.querySelector("#links-item").textContent = `Agenda item: ${item.content}`;
  document.querySelector("#links-list").replaceChildren(...item.archive_items.map(makeLinkRow));
  document.querySelector("#no-links").hidden = item.archive_items.length > 0;
  showArchiveChoices(item.archive_items);
}

// ---------- Opening and closing ----------

async function openLinks(item) {
  linkedItemId = item.id;
  resetForm(linksForm, linksMessage);
  showLinks();
  linksDialog.showModal();

  const { data, error } = await database
    .from("archive_items")
    .select("id, title, folder, roles(rank)")
    .order("title");
  if (error) {
    showMessage(linksMessage, "error",
      "Error: the archive items could not load. Check your internet and reload the page.");
    return;
  }
  archiveItems = data.filter(canLink);
  showLinks();
}

// openDialog in js/dialogs.js cannot do this, because each change makes new buttons.
// The button is gone if someone else just deleted this agenda item.
linksDialog.addEventListener("close", function () {
  const button = document.getElementById(`links-${linkedItemId}`);
  (button || agendaTitle).focus();
});

// ---------- Saving ----------

async function saveLinkChange(request, successText) {
  clearMessage(linksMessage);
  const { error } = await request;
  if (error) {
    showMessage(linksMessage, "error", saveErrorText);
    return;
  }

  const isLoaded = await loadAgenda();
  // The agenda item is missing if someone else just deleted it.
  if (!isLoaded || !findLinkedItem()) {
    showMessage(linksMessage, "error",
      "Error: the change was saved, but the new list could not load. Reload the page.");
    return;
  }
  showLinks();
  showMessage(linksMessage, "success", successText);
}

// In both requests, "single" gives an error if no row changed. Without it, a
// blocked change would look like it worked.

async function addLink() {
  const request = database
    .from("agenda_links")
    .insert({ agenda_item_id: linkedItemId, archive_item_id: archiveField.value })
    .select("archive_item_id")
    .single();
  await saveLinkChange(request, "Success: the archive item was linked.");
  return false;
}

async function removeLink(archiveItem) {
  // The Add button is off during every save, so two changes cannot get mixed up.
  if (linksButton.disabled) {
    return;
  }
  linksButton.disabled = true;

  const request = database
    .from("agenda_links")
    .delete()
    .eq("agenda_item_id", linkedItemId)
    .eq("archive_item_id", archiveItem.id)
    .select("archive_item_id")
    .single();
  await saveLinkChange(request, "Success: the link was removed.");

  linksButton.disabled = false;
  // The button that was pressed may be gone, so move keyboard focus to the title.
  linksTitle.focus();
}

setUpForm(linksForm, linksMessage, addLink);
setUpClosing(linksDialog, document.querySelector("#links-close"));
