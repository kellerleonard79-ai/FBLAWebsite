// Asks before deleting an account. js/delete-dialog.js has the pop-up. The members page
// rejects sign-ups with this, and the profile page deletes members.
//
// manageAccount is in js/member-actions.js. Each page has its own showDeleted function.

function describeAccount(member) {
  return `${member.full_name}, student number ${member.student_number}`;
}

function askToRejectSignUp(member, button) {
  openDeleteQuestion({
    title: "Reject this sign-up?",
    name: describeAccount(member),
    warning: "This deletes their account. They can sign up again.",
    buttonText: "Reject",
    action: () => manageAccount("delete", member.id),
    showChanges: () => showDeleted(member),
  }, button);
}

function askToDeleteMember(member, button) {
  openDeleteQuestion({
    title: "Delete this account?",
    name: describeAccount(member),
    warning: "The member and their details will be gone. You cannot undo this. For someone " +
      "who left school, you can change their status to Graduated instead.",
    action: () => manageAccount("delete", member.id),
    showChanges: () => showDeleted(member),
  }, button);
}
