// Shared parts of every form: checking fields, showing messages, emptying a form, and
// stopping a button from being pressed twice.
//
// Each field needs a data-error with its error text, and an empty paragraph
// whose id is the field's id plus "-error". A text box (textarea) needs these only
// if it is required.

function checkField(field) {
  // "required" accepts spaces, and a text box cannot have a pattern. Removing the
  // spaces at the ends makes a text box with only spaces count as empty.
  if (field.tagName === "TEXTAREA") {
    field.value = field.value.trim();
  }

  const isValid = field.checkValidity();
  const errorText = document.getElementById(`${field.id}-error`);

  field.setAttribute("aria-invalid", !isValid);
  errorText.textContent = isValid ? "" : `Error: ${field.dataset.error}`;
  return isValid;
}

function checkAllFields(form) {
  const fields = [...form.querySelectorAll("input, select, textarea[required]")];
  const wrongFields = fields.filter((field) => !checkField(field));

  // Screen readers read a field's error when the field gets focus.
  if (wrongFields.length > 0) {
    wrongFields[0].focus();
  }
  return wrongFields.length === 0;
}

// The database's messages start with a capital letter, but our errors do not.
function startLowercase(text) {
  return text[0].toLowerCase() + text.slice(1);
}

// The box needs role="alert", so screen readers read the message right away.
// Type is "success" or "error".
function showMessage(box, type, text) {
  box.className = `message message-${type}`;
  box.textContent = text;
  // The button that was pressed may be far from the message, above all on a phone.
  if (type === "success") {
    box.scrollIntoView({ block: "center" });
  }
}

function clearMessage(box) {
  box.className = "";
  box.textContent = "";
}

// Moves keyboard focus to a heading after a change, because the button that was pressed
// may be gone. Moving focus can scroll the message off the screen, so this scrolls back.
function focusHeading(heading, messageBox) {
  heading.focus();
  messageBox.scrollIntoView({ block: "center" });
}

// Empties a form before it opens, with nothing left from the last time.
function resetForm(form, messageBox) {
  form.reset();
  clearMessage(messageBox);
  form.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  form.querySelectorAll("[aria-invalid]").forEach((field) => field.removeAttribute("aria-invalid"));
}

// "send" is the function that does the form's work. It returns true when the
// form is finished, so the button stays off while the next page loads.
function setUpForm(form, messageBox, send) {
  const button = form.querySelector("button[type='submit']");

  form.addEventListener("submit", async function (event) {
    event.preventDefault();
    clearMessage(messageBox);
    if (!checkAllFields(form)) {
      return;
    }

    // The form cannot be sent again while its button is off, even with Enter.
    button.disabled = true;
    const isFinished = await send();
    if (!isFinished) {
      button.disabled = false;
      // Turning the button off drops keyboard focus, so put it back.
      button.focus();
    }
  });
}
