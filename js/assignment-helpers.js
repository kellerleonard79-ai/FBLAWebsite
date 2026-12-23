// Small jobs that the other files starting with "assignment-" share.

// ---------- Dates ----------

// Without a time, the browser would treat the date as London time, and show the
// day before in Florida.
function formatDate(date) {
  return new Date(`${date}T00:00`).toLocaleDateString("en-US", { dateStyle: "full" });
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

// Closing in the middle of a save could mix up two tasks, so wait until it ends.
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
