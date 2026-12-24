// Starts the job guides page: checks permission, loads the guides, and shows the one
// that was chosen. The rest is in job-guide-list.js and job-guide-form.js.
//
// Officers typed most of what this page shows, so these files only use textContent
// for it, never innerHTML. That way typed code cannot run.

const guidesMessage = document.querySelector("#guides-message");
const positionField = document.querySelector("#guide-position");
const guide = document.querySelector("#guide");
const guideTitle = document.querySelector("#guide-title");

// The other job guide files use this.
let currentMember = null;

function showLoadError() {
  showMessage(guidesMessage, "error",
    "Error: the guides could not load. Check your internet and reload the page.");
}

// The database checks this too. Here it only decides if the button shows. Old
// officers can add to the guide of the position they had.
function canAdd(position) {
  return currentMember.position === position ||
    currentMember.oldTerms.some((term) => term.officer_position === position);
}

// ---------- Loading ----------

// Returns true if it worked.
async function showPositionChoices() {
  const { data, error } = await database
    .from("positions")
    .select("title, group_name")
    .order("sort_order");
  if (error) {
    showLoadError();
    return false;
  }

  // The oldest class goes first.
  const groups = ["Executive", "Senior", "Junior", "Sophomore", "Freshman"];
  groups.forEach(function (group) {
    const positions = data.filter((position) => position.group_name === group);
    positions.forEach((position) => positionField.add(new Option(position.title)));
  });
  return true;
}

// Loads one guide at a time, because Supabase sends at most 1,000 rows and the guides
// grow every year. Returns true if it worked.
async function showGuide() {
  const position = positionField.value;
  const { data, error } = await database
    .from("job_guide_entries")
    .select("*")
    .eq("position", position)
    // The newest advice goes first.
    .order("added_at", { ascending: false });

  // Someone may have chosen another guide while this one was loading.
  if (positionField.value !== position) {
    return false;
  }
  if (error) {
    // Hides the old guide, so its entries never show under the wrong name.
    guide.hidden = true;
    showLoadError();
    return false;
  }

  guideTitle.textContent = position;
  document.querySelector("#add-entry").hidden = !canAdd(position);
  showSections(data);
  guide.hidden = false;
  return true;
}

// Shows the guide again after an entry was saved.
async function showChanges(messageText) {
  if (await showGuide()) {
    showMessage(guidesMessage, "success", messageText);
  }
  // The button that was pressed may be gone, so move keyboard focus to the guide.
  guideTitle.focus();
}

// ---------- Old officers ----------

// Each old term has its own last day.
function showOldTerms() {
  const box = document.querySelector("#old-access");
  currentMember.oldTerms.forEach(function (term) {
    addText(box, "p", `Your term as ${term.officer_position} ended. Until ` +
      `${formatDate(term.last_day)}, you can still read the guides and add to the ` +
      `${term.officer_position} guide. You cannot edit its entries.`)
      .className = "message";
  });
}

// ---------- Setup ----------

// The Officer Handoff page links to one guide, with an address like
// job-guides.html?position=Executive%20Treasurer. Without that, start with the member's
// own guide.
function chooseFirstGuide() {
  const linkedPosition = new URLSearchParams(location.search).get("position");
  const oldTerm = currentMember.oldTerms[0];
  positionField.value = linkedPosition || currentMember.position ||
    (oldTerm && oldTerm.officer_position);

  // Nothing is chosen if that position does not exist, so choose the first guide.
  if (positionField.selectedIndex === -1) {
    positionField.selectedIndex = 0;
  }
}

async function startGuides() {
  currentMember = await memberReady;
  if (!currentMember) {
    return;
  }

  // The database decides, because old officers can read the guides for 4 weeks.
  const { data: canRead, error } = await database.rpc("can_read_guides");
  if (error) {
    showLoadError();
    return;
  }
  if (!canRead) {
    showOnly(`<h1 class="page-title">Job Guides</h1>
      <p role="status">Only officers can read the job guides.</p>`);
    return;
  }

  showOldTerms();
  if (!(await showPositionChoices())) {
    return;
  }

  chooseFirstGuide();
  document.querySelector("#guides").hidden = false;
  await showGuide();
}

positionField.addEventListener("change", function () {
  clearMessage(guidesMessage);
  showGuide();
});
startGuides();
