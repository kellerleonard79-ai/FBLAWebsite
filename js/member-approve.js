// The pop-up form where an admin checks a sign-up and approves it.

const approveDialog = document.querySelector("#approve-dialog");
const approveForm = document.querySelector("#approve-form");
const approveMessage = document.querySelector("#approve-message");

let memberToApprove = null;

function openApproveForm(member, button) {
  memberToApprove = member;
  clearMessage(approveMessage);
  document.querySelector("#approve-name").textContent = `${member.full_name}, ${member.email}`;
  approveForm.elements["approve-number"].value = member.student_number;
  approveForm.elements["approve-grade"].value = member.grade || "";
  // Clears any errors left from the last time this was open.
  checkAllFields(approveForm);
  button.dataset.opens = "approve-dialog";
  openDialog(button);
}

async function approveMember() {
  // Remember the member, in case another one is chosen before this finishes.
  const member = memberToApprove;
  const errorText = await saveMember(member.id, {
    student_number: approveForm.elements["approve-number"].value.trim(),
    grade: Number(approveForm.elements["approve-grade"].value),
    status: "active",
  });
  if (errorText) {
    showMessage(approveMessage, "error", errorText);
    return false;
  }

  approveDialog.close();
  await showChanges(`Success: ${member.full_name} is approved.`);
  return false;
}

setUpForm(approveForm, approveMessage, approveMember);
document.querySelector("#approve-cancel").addEventListener("click", () => approveDialog.close());
