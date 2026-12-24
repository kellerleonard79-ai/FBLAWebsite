// Shows the entries of one guide, in four parts.

// The database only accepts these four.
const monthlySection = "What to do each month";
const guideSections = [
  "What the job is", monthlySection, "Who to contact", "Advice for the next officer",
];

// School starts in August, so the guides do too. The database saves months as numbers.
const schoolMonths = [8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6, 7];

function getMonthName(month) {
  // JavaScript counts months from 0. The year does not matter here.
  return new Date(2000, month - 1).toLocaleDateString("en-US", { month: "long" });
}

// The database checks this too. Here it only decides if the button shows.
function canEdit(entry) {
  return currentMember.role === "Admin" ||
    (entry.written_by === currentMember.id && entry.position === currentMember.position);
}

// The Officer Handoff page uses this too.
function makeEntryCard(entry) {
  const card = document.createElement("article");
  card.className = "card";
  if (entry.month) {
    addText(card, "h4", getMonthName(entry.month)).style.marginTop = "0";
  }
  // Keeps the new lines that the officer typed.
  addText(card, "p", entry.body).style.whiteSpace = "pre-wrap";
  addText(card, "p", `Written by ${entry.writer_name}, ` +
    `${entry.school_year}–${entry.school_year + 1} school year`);
  return card;
}

function makeEditableCard(entry) {
  const card = makeEntryCard(entry);
  if (canEdit(entry)) {
    // The first words tell a screen reader user which entry the button is for.
    const place = entry.month ? getMonthName(entry.month) : entry.section;
    addButton(card, "Edit", `${place}, ${entry.body.slice(0, 40)}`,
      (button) => openEntryForm(entry, button));
  }
  return card;
}

function compareMonths(a, b) {
  return schoolMonths.indexOf(a.month) - schoolMonths.indexOf(b.month);
}

function makeSection(name, guideEntries) {
  const section = document.createElement("div");
  section.className = "section";
  addText(section, "h3", name);

  const found = guideEntries.filter((entry) => entry.section === name);
  if (found.length === 0) {
    addText(section, "p", "Nobody has written this part yet.");
    return section;
  }

  // Entries in the same month stay in order, with the newest first.
  if (name === monthlySection) {
    found.sort(compareMonths);
  }
  const list = addText(section, "div", "");
  list.className = "columns";
  list.append(...found.map(makeEditableCard));
  return section;
}

function showSections(guideEntries) {
  document.querySelector("#guide-sections").replaceChildren(
    ...guideSections.map((name) => makeSection(name, guideEntries)));
}
