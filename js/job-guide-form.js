// The pop-up form that adds an entry to a guide or edits one.

const entryDialog = document.querySelector("#entry-dialog");
const entryForm = document.querySelector("#entry-form");
const entryMessage = document.querySelector("#entry-message");
const sectionField = document.querySelector("#entry-section");
const monthField = document.querySelector("#entry-month");
const bodyField = document.querySelector("#entry-body");

// The entry being edited. It is null while adding a new one.
let editedEntry = null;

// ---------- Opening the form ----------

function addChoices() {
  guideSections.forEach((name) => sectionField.add(new Option(name)));

  monthField.add(new Option("Choose a month", ""));
  schoolMonths.forEach((month) => monthField.add(new Option(getMonthName(month), month)));
}

// Only the monthly part has a month. Turning the field off also stops js/forms.js
// from checking it.
function showMonthField() {
  const isMonthly = sectionField.value === monthlySection;
  document.querySelector("#month-field").hidden = !isMonthly;
  monthField.disabled = !isMonthly;
}

function prepareForm(entry) {
  editedEntry = entry;
  resetForm(entryForm, entryMessage);
  document.querySelector("#entry-dialog-title").textContent =
    entry ? "Edit entry" : "Add to this guide";
  document.querySelector("#entry-guide").textContent = `Guide: ${positionField.value}`;
  if (entry) {
    sectionField.value = entry.section;
    monthField.value = entry.month || "";
    bodyField.value = entry.body;
  }
  showMonthField();
}

function openEntryForm(entry, button) {
  prepareForm(entry);
  button.dataset.opens = "entry-dialog";
  openDialog(button);
}

// ---------- Saving ----------

async function saveEntry() {
  const row = {
    section: sectionField.value,
    // The database needs null, not empty text, when there is no month.
    month: sectionField.value === monthlySection ? Number(monthField.value) : null,
    body: bodyField.value.trim(),
  };
  // An entry can never move to a different guide, so only a new one sends this.
  if (!editedEntry) {
    row.position = positionField.value;
  }

  // js/meeting-helpers.js has saveRow and saveErrorText.
  const { error } = await saveRow("job_guide_entries", row, editedEntry);
  if (error) {
    showMessage(entryMessage, "error", saveErrorText);
    return false;
  }

  entryDialog.close();
  await showChanges("Success: the entry was saved.");
  return false;
}

// ---------- Setup ----------

addChoices();
sectionField.addEventListener("change", showMonthField);
setUpForm(entryForm, entryMessage, saveEntry);
setUpClosing(entryDialog, document.querySelector("#entry-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));
