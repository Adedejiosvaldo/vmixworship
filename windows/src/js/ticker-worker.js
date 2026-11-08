// Steady frame clock. Worker timers keep running when the control window is
// minimised or covered, so recording and the stream never freeze.
let timer = null;
onmessage = (e) => {
  clearInterval(timer);
  timer = setInterval(() => postMessage(0), 1000 / (e.data || 30));
};
