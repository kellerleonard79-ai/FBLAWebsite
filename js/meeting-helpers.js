// Small jobs that the other files starting with "meeting-" share.

const saveErrorText = "Error: this was not saved. Check your internet and try again. " +
  "If it still does not work, reload the page.";

// ---------- Dates and times ----------

// Without a time, the browser would treat the date as London time, and show the
// day before in Florida.
function formatDate(date) {
  return new Date(`${date}T00:00`).toLocaleDateString("en-US", { dateStyle: "full" });
}

// Turns "15:00:00" into "3:00 PM". The day does not matter here.
function formatTime(time) {
  return new Date(`2000-01-01T${time}`).toLocaleTimeString("en-US", { timeStyle: "short" });
}

// Today's date where the member is, written like 2026-01-31.
function getToday() {
  return new Date().toLocaleDateString("en-CA");
}

// ---------- Adding things to the page ----------

function addText(parent, tagName, text) {
  const element = document.createElement(tagName);
  element.textContent = text;
  parent.append(element);
  return element;
}

// "description" tells screen reader users what the button is for, because "Edit"
// alone does not.
function addButton(parent, text, description, whenClicked) {
  const button = addText(parent, "button", text);
  button.type = "button";
  button.className = "button button-secondary button-small";
  button.setAttribute("aria-label", `${text}: ${description}`);
  button.addEventListener("click", () => whenClicked(button));
  return button;
}

// ---------- Pop-up forms ----------

function resetForm(form, messageBox) {
  form.reset();
  clearMessage(messageBox);
  form.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  form.querySelectorAll("[aria-invalid]").forEach((field) => field.removeAttribute("aria-invalid"));
}

// Closing in the middle of a save could mix up two rows, so wait until it ends.
// js/forms.js turns the save button off during a save.
function setUpClosing(dialog, cancelButton) {
  const isSaving = () => dialog.querySelector("button[type='submit']").disabled;

  cancelButton.addEventListener("click", function () {
    if (!isSaving()) {
      dialog.close();
    }
  });
  // The browser sends "cancel" when someone presses Escape.
  dialog.addEventListener("cancel", function (event) {
    if (isSaving()) {
      event.preventDefault();
    }
  });
}

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(tableName, row, editedRow) {
  const table = database.from(tableName);
  const request = editedRow ? table.update(row).eq("id", editedRow.id) : table.insert(row);
  return request.select("id").single();
}
