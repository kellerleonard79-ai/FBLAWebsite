// The pop-up form that adds or edits an agenda item.

const itemDialog = document.querySelector("#item-dialog");
const itemForm = document.querySelector("#item-form");
const itemMessage = document.querySelector("#item-message");
const itemFields = itemForm.elements;

// The item being edited. It is null while adding a new one.
let editedItem = null;

function prepareItemForm(item) {
  editedItem = item;
  resetForm(itemForm, itemMessage);
  document.querySelector("#item-dialog-title").textContent =
    item ? "Edit agenda item" : "Add an agenda item";

  if (item) {
    itemFields["item-section"].value = item.section;
    itemFields["item-content"].value = item.content;
    itemFields["item-status"].value = item.status;
    itemFields["item-notes"].value = item.notes;
  }
}

function openItemForm(item, button) {
  prepareItemForm(item);
  button.dataset.opens = "item-dialog";
  openDialog(button);
}

async function saveItem() {
  const row = {
    section: itemFields["item-section"].value,
    content: itemFields["item-content"].value.trim(),
    status: itemFields["item-status"].value,
    notes: itemFields["item-notes"].value.trim(),
  };
  // An item always stays in the meeting it was added to.
  if (!editedItem) {
    row.meeting_id = agendaMeetingId;
  }

  const { error } = await saveRow("agenda_items", row, editedItem);
  if (error) {
    showMessage(itemMessage, "error", saveErrorText);
    return false;
  }

  itemDialog.close();
  await showAgendaChanges("Success: the agenda item was saved.");
  return false;
}

itemFields["item-section"].replaceChildren(
  ...sectionNames.map((name) => new Option(name, name)));
setUpForm(itemForm, itemMessage, saveItem);
setUpClosing(itemDialog, document.querySelector("#item-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-item-button").addEventListener("click", () => prepareItemForm(null));
