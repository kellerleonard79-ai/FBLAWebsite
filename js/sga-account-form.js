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

function prepareForm(account) {
  editedAccount = account;
  resetForm(accountForm, accountMessage);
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

async function saveAccount() {
  const row = {
    name: accountFields["account-name"].value.trim(),
    link: accountFields["account-link"].value.trim(),
    position: accountFields["account-position"].value,
    login_name: accountFields["account-login"].value.trim(),
    access_notes: accountFields["account-notes"].value.trim(),
  };
  const { error } = await saveRow("sga_accounts", row, editedAccount);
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

setUpForm(accountForm, accountMessage, saveAccount);
setUpClosing(accountDialog, document.querySelector("#account-cancel"));

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));
