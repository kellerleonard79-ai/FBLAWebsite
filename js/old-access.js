// Tells an old officer how long they can still see their old pages. The database
// ends this access by itself, 4 weeks after their term ends.
//
// A page that uses this needs <div id="old-access" role="status"></div>.

// Returns the old term that still lets this member see something that needs this
// permission. It is undefined if they do not need an old term, or do not have one.
function findOldTerm(member, permission) {
  if (member.permissions.includes(permission)) {
    return undefined;
  }
  // The list starts with the term that has the latest last day.
  return member.oldTerms.find((term) => term.permissions.includes(permission));
}

// "what" is what they can still see, such as "the bookkeeping records".
function showOldAccess(term, what) {
  // Without a time, the browser would treat the date as London time, and show the
  // day before in Florida.
  const lastDay = new Date(`${term.last_day}T00:00`)
    .toLocaleDateString("en-US", { dateStyle: "long" });

  const box = document.querySelector("#old-access");
  box.className = "message";
  box.textContent = `Your term as ${term.officer_position} ended. Until ${lastDay}, ` +
    `you can still see ${what}, but you cannot make changes.`;
}
