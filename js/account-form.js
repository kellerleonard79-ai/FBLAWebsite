// The pop-up form that adds an SGA account or edits one. It never asks for a
// password, and the database has no place to keep one.

const accountDialog = document.querySelector("#account-dialog");
const accountForm = document.querySelector("#account-form");
const accountMessage = document.querySelector("#account-message");
const accountFields = accountForm.elements;

// The account being edited. It is null while adding a new one.
let editedAccount = null;

// ---------- Opening the form ----------

// Fills the position list from the database, so it always matches. Returns true if
// it worked.
async function showPositionChoices() {
  const { data, error } = await database
    .from("positions").select("title").order("group_name").order("sort_order");
  if (error) {
    return false;
  }
  data.forEach((position) =>
    accountFields["account-position"].add(new Option(position.title, position.title)));
  return true;
}

function clearFieldErrors() {
  accountForm.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  accountForm.querySelectorAll("[aria-invalid]")
    .forEach((field) => field.removeAttribute("aria-invalid"));
}

function prepareForm(account) {
  editedAccount = account;
  accountForm.reset();
  clearFieldErrors();
  clearMessage(accountMessage);
  document.querySelector("#account-dialog-title").textContent =
    account ? "Edit account" : "Add an account";

  if (account) {
    accountFields["account-name"].value = account.name;
    accountFields["account-link"].value = account.link;
    accountFields["account-position"].value = account.position;
    accountFields["account-login"].value = account.login_name;
    accountFields["account-notes"].value = account.access_notes;
  }
}

function openEditForm(account, button) {
  prepareForm(account);
  button.dataset.opens = "account-dialog";
  openDialog(button);
}

// ---------- Saving ----------

// "single" gives an error if no row was saved. Without it, a blocked update would
// look like it worked.
function saveRow(row) {
  const table = database.from("sga_accounts");
  const request = editedAccount
    ? table.update(row).eq("id", editedAccount.id)
    : table.insert(row);
  return request.select("id").single();
}

async function saveAccount() {
  const { error } = await saveRow({
    name: accountFields["account-name"].value.trim(),
    link: accountFields["account-link"].value.trim(),
    position: accountFields["account-position"].value,
    login_name: accountFields["account-login"].value.trim(),
    access_notes: accountFields["account-notes"].value.trim(),
  });
  if (error) {
    showMessage(accountMessage, "error",
      "Error: this account was not saved. Check your internet and try again. If it still " +
      "does not work, reload the page.");
    return false;
  }

  accountDialog.close();
  await showChanges("Success: the account was saved.");
  return false;
}

// ---------- Setup ----------

// Closing in the middle of a save could mix up two accounts, so wait until it ends.
function isSaving() {
  return document.querySelector("#account-save").disabled;
}

setUpForm(accountForm, accountMessage, saveAccount);

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));

document.querySelector("#account-cancel").addEventListener("click", function () {
  if (!isSaving()) {
    accountDialog.close();
  }
});

// The browser sends "cancel" when someone presses Escape.
accountDialog.addEventListener("cancel", function (event) {
  if (isSaving()) {
    event.preventDefault();
  }
});
