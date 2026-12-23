// Asks before deleting an account. The members page uses it to reject a sign-up,
// and the profile page uses it to delete a member.
//
// Each page has its own words in the pop-up, and its own showDeleted function.

const deleteDialog = document.querySelector("#delete-dialog");
const deleteForm = document.querySelector("#delete-form");
const deleteMessage = document.querySelector("#delete-message");

let memberToDelete = null;

function openDeleteQuestion(member, button) {
  memberToDelete = member;
  clearMessage(deleteMessage);
  document.querySelector("#delete-name").textContent =
    `${member.full_name}, student number ${member.student_number}`;
  button.dataset.opens = "delete-dialog";
  openDialog(button);
}

async function deleteMember() {
  // Remember the member, in case another one is chosen before this finishes.
  const member = memberToDelete;
  const errorText = await manageAccount("delete", member.id);
  if (errorText) {
    showMessage(deleteMessage, "error", errorText);
    return false;
  }

  deleteDialog.close();
  await showDeleted(member);
  return false;
}

setUpForm(deleteForm, deleteMessage, deleteMember);
document.querySelector("#delete-cancel").addEventListener("click", () => deleteDialog.close());
