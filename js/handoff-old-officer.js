// Shows an old officer what to do before they go, and how far the new officer is.

const oldOfficerBox = document.querySelector("#old-officer");

function addToDoList(part, position) {
  const list = addText(part, "ul", "");
  const guideItem = addText(list, "li", "");
  addLink(guideItem, `Add what you know to the ${position} guide`, getGuideAddress(position));
  guideItem.append(". Write down what the next officer needs.");

  const accountItem = addText(list, "li", "");
  addLink(accountItem, "Check that the SGA accounts list is right", "/pages/accounts.html");
  accountItem.append(". If something is wrong, tell the new officer or an admin.");
}

// They only see the steps. The database refuses if they try to change one.
async function addProgress(part, handoff) {
  if (!handoff) {
    addText(part, "p", "There is no new officer yet, so there is no progress to show.");
    return;
  }

  const steps = await loadSteps(handoff);
  if (!steps) {
    showLoadError();
    return;
  }
  addText(part, "h3", `How far along ${handoff.new_officer_name} is`);
  addText(part, "p", describeSteps(handoff.steps_total, handoff.steps_done));
  const list = addText(part, "ul", "");
  steps.forEach(function (step) {
    const item = addText(list, "li", `${step.name === "SGA account" ? step.title : step.name} `);
    addLabel(item, step.doneId ? "Done" : "Not done", step.doneId ? "label-success" : "");
  });
}

async function addOldTerm(term, handoffs) {
  const part = addText(oldOfficerBox, "section", "");
  part.className = "section";
  addText(part, "h2", `Before you go: ${term.officer_position}`);
  addText(part, "p", `Your term as ${term.officer_position} ended. You can do these until ` +
    `${formatDate(term.last_day)}:`);
  addToDoList(part, term.officer_position);

  const handoff = handoffs.find((one) =>
    one.old_officer_id === currentMember.id && one.officer_position === term.officer_position);
  await addProgress(part, handoff);
}

// The database lists old terms for 4 weeks. Most people have none, or only one.
async function showOldOfficer(handoffs) {
  oldOfficerBox.replaceChildren();
  for (const term of currentMember.oldTerms) {
    await addOldTerm(term, handoffs);
  }
}
