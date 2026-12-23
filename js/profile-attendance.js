// Shows how many meetings the member on the profile page attended and missed.
// The database counts them, and decides who may see the counts.

const attendanceMessage = document.querySelector("#attendance-message");

async function showMeetingCounts(memberId) {
  clearMessage(attendanceMessage);
  document.querySelector("#attendance").hidden = false;

  const { data: counts, error } = await database
    .rpc("meeting_counts", { which_member: memberId })
    .single();
  document.querySelector("#attendance-counts").hidden = error !== null;
  if (error) {
    showMessage(attendanceMessage, "error",
      "Error: the meeting counts could not load. Check your internet and reload the page.");
    return;
  }

  document.querySelector("#attended-count").textContent = `Attended: ${counts.attended_count}`;
  document.querySelector("#missed-count").textContent = `Missed: ${counts.missed_count}`;
}
