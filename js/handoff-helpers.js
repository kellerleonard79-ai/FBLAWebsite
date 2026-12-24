// Small jobs that the dashboard and the files starting with "handoff-" share.

// The database only sends the handoffs that this person may see. The newest is first.
function loadHandoffs() {
  return database.rpc("handoff_list");
}

// The handoff where this member is the new officer. It is undefined if they have none.
// Someone may have old handoffs from positions they do not have anymore.
function findOwnHandoff(handoffs) {
  return handoffs.find((handoff) =>
    handoff.new_officer_id === currentMember.id &&
    handoff.officer_position === currentMember.position);
}

function describeSteps(total, done) {
  if (done === total) {
    return `All ${total} steps are done.`;
  }
  const left = total - done;
  return `${left} of ${total} steps ${left === 1 ? "is" : "are"} left.`;
}

// The name is empty if their account was deleted.
function getOldOfficerName(handoff) {
  return handoff.old_officer_name || "A former member";
}
