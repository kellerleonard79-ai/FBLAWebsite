// Shows admins and the adviser every handoff from this school year.

// Losing a position does not remove the Admin role, so someone has to do it by hand.
function addAdminWarning(card, handoff) {
  const warning = addText(card, "p", `${handoff.old_officer_name} still has the Admin role. ` +
    "Losing a position does not remove it. If they should not be an admin anymore, ");
  warning.className = "message message-error";
  const link = addLink(warning, `change the role on ${handoff.old_officer_name}'s profile`,
    `/pages/profile.html?member=${handoff.old_officer_id}`);
  link.style.color = "inherit";
  warning.append(".");
}

function makeHandoffCard(handoff) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", handoff.officer_position);

  const isDone = handoff.steps_done === handoff.steps_total;
  addLabel(addText(card, "p", ""), describeSteps(handoff.steps_total, handoff.steps_done),
    isDone ? "label-success" : "");

  const details = addText(card, "p", "");
  // append shows text the same safe way that textContent does.
  details.append(`Last officer: ${getOldOfficerName(handoff)}`, document.createElement("br"),
    `New officer: ${handoff.new_officer_name}`, document.createElement("br"),
    `Started ${formatDate(handoff.started_on)}`);

  if (handoff.warn_about_admin) {
    addAdminWarning(card, handoff);
  }
  return card;
}

// The database sends admins this school year's handoffs.
function showAllHandoffs(handoffs) {
  document.querySelector("#handoff-list").replaceChildren(...handoffs.map(makeHandoffCard));
  document.querySelector("#no-handoffs").hidden = handoffs.length > 0;
  document.querySelector("#all-handoffs").hidden = false;
}
