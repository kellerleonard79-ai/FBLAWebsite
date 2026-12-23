// Changes other people's accounts. The members page and the profile page use this.
// The database and the server check every rule again.
//
// Both functions return an error message, or an empty string if it worked.

async function saveMember(memberId, changes) {
  // "single" gives an error if no row was saved. Without it, a blocked update
  // would look like it worked.
  const { error } = await database
    .from("members")
    .update(changes)
    .eq("id", memberId)
    .select("id")
    .single();
  if (!error) {
    return "";
  }

  // 23505 is the database's code for a value that must be unique.
  if (error.code === "23505") {
    return "Error: another member already has that student number.";
  }
  return "Error: nothing was saved. Check your internet and try again. If it still " +
    "does not work, reload the page.";
}

// Action is "set-password" or "delete". Only the server can do these, because
// they need the secret key.
async function manageAccount(action, memberId, password) {
  const { error } = await database.functions.invoke("manage-account", {
    body: { action, memberId, password },
  });
  if (!error) {
    return "";
  }

  // With these two codes, the server said why it refused.
  if ([400, 403].includes(error.context.status)) {
    const answer = await error.context.json();
    return `Error: ${answer.error}`;
  }
  return "Error: nothing was changed. Check your internet and try again. If it still " +
    "does not work, reload the page.";
}
