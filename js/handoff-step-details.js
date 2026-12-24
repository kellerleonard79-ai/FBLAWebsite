// Fills in what the new officer sees in each step of a handoff.

function showStepError(box) {
  showMessage(addText(box, "div", ""), "error",
    "Error: this step could not load. Check your internet and reload the page.");
}

function addLink(parent, text, address) {
  const link = addText(parent, "a", text);
  link.href = address;
  return link;
}

// encodeURIComponent lets an address hold a position with spaces in its name.
function getGuideAddress(position) {
  return `/pages/job-guides.html?position=${encodeURIComponent(position)}`;
}

// ---------- Each step ----------

function addLastOfficer(box, handoff) {
  addText(box, "p", `${getOldOfficerName(handoff)} was ${handoff.officer_position} before you.`);
  addText(box, "p", "Ask them what went well, what they would change, and what is coming up.");
}

async function addGuide(box, handoff) {
  const { data, error } = await database
    .from("job_guide_entries")
    .select("*")
    .eq("position", handoff.officer_position)
    .order("added_at", { ascending: false })
    .limit(3);
  if (error) {
    showStepError(box);
    return;
  }

  if (data.length === 0) {
    addText(box, "p", "Nobody has written in this guide yet.");
  } else {
    addText(box, "p", "The newest entries:");
    const list = addText(box, "div", "");
    list.className = "columns";
    data.forEach(function (entry) {
      // Says which part of the guide it is from, above the entry itself.
      const part = document.createElement("p");
      addLabel(part, entry.section, "");
      const card = makeEntryCard(entry);
      card.prepend(part);
      list.append(card);
    });
  }
  const linkLine = addText(box, "p", "");
  addLink(linkLine, `Read the whole ${handoff.officer_position} guide`,
    getGuideAddress(handoff.officer_position));
}

// The database leaves out the items that the new officer's role cannot see.
async function addArchives(box, handoff) {
  const { data, error } = await database
    .from("archive_items")
    .select("title, file_path, link")
    .eq("added_by", handoff.old_officer_id)
    .order("added_at", { ascending: false });
  if (error) {
    showStepError(box);
    return;
  }

  if (data.length === 0) {
    addText(box, "p", "The last officer did not add any archive items that you can see.");
    return;
  }
  const buttons = addText(box, "div", "");
  buttons.className = "button-row";
  buttons.style.marginBottom = "1rem";
  data.forEach((archiveItem) => addOpenButton(buttons, archiveItem, stepsMessage));
}

async function addMovedTasks(box, handoff) {
  const { data, error } = await database
    .from("tasks")
    .select("title, due_date, everyone_must_submit, roster, task_submissions(member_id)")
    .in("id", handoff.moved_tasks)
    .order("due_date", { nullsFirst: false });
  if (error) {
    showStepError(box);
    return;
  }

  const unfinished = data.filter(needsMyWork);
  if (unfinished.length === 0) {
    addText(box, "p", "You have no unfinished tasks from the last officer.");
  } else {
    const list = addText(box, "ul", "");
    unfinished.forEach((task) => addTaskLine(list, task));
  }
  addLink(addText(box, "p", ""), "See all assignments", "/pages/assignments.html");
}

function addAccount(box, account) {
  addAccountDetails(box, account);
  const linkLine = addText(box, "p", "");
  linkLine.append(makeOpenLink(account));
}

// ---------- Choosing the step ----------

// Each step loads by itself, so one problem does not stop the others.
function addStepDetails(box, handoff, step) {
  if (step.name === "Last officer") {
    addLastOfficer(box, handoff);
  } else if (step.name === "Job guide") {
    addGuide(box, handoff);
  } else if (step.name === "Archive items") {
    addArchives(box, handoff);
  } else if (step.name === "Unfinished tasks") {
    addMovedTasks(box, handoff);
  } else {
    addAccount(box, step.account);
  }
}
