// Shared parts of every form: checking fields, showing messages, and stopping a
// button from being pressed twice.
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

// The box needs role="alert", so screen readers read the message right away.
// Type is "success" or "error".
function showMessage(box, type, text) {
  box.className = `message message-${type}`;
  box.textContent = text;
}

function clearMessage(box) {
  box.className = "";
  box.textContent = "";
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
