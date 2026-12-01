let backgroundSound;

// Audio is a browser global. Creating it lazily keeps this module importable in
// Node (e.g. during `spago test`) where `Audio` is not defined.
function getBackgroundSound() {
  if (backgroundSound === undefined) {
    backgroundSound =
      typeof Audio === "undefined" ? null : new Audio("loadingSound.mp3");
  }
  return backgroundSound;
}

function startAudio(audio) {
  if (!audio) return;
  console.log("[Modal.js] Starting audio: " + audio.src);
  try {
    audio.play();
  } catch (err) {
    console.log("[Modal.js] Error playing the audio: " + JSON.stringify(err));
  }
}

function stopBackground(audio) {
  if (!audio) return;
  console.log("[Modal.js] Stopping audio: " + audio.src);
  try {
    audio.pause();
    audio.currentTime = 0;
  } catch (err) {
    console.log("[Modal.js] Error stopping the audio: " + JSON.stringify(err));
  }
}

export function showModal(id) {
  return function (maybeTimeout) {
    return function () {
      const el = document.getElementById(id);
      const modal = bootstrap.Modal.getOrCreateInstance(el);
      // Remember the opener so focus can return to it when the modal closes.
      const opener = document.activeElement;
      modal.show();
      startAudio(getBackgroundSound());
      el.addEventListener(
        "hidden.bs.modal",
        () => {
          console.log("[Modal.js] Modal closed " + id);
          stopBackground(getBackgroundSound());
          if (
            opener &&
            opener !== document.body &&
            document.contains(opener) &&
            typeof opener.focus === "function"
          ) {
            opener.focus({ preventScroll: true });
          }
        },
        { once: true },
      );
      console.log(
        `[Modal.js] Setting Timeout: ${JSON.stringify(maybeTimeout)}`,
      );
      if (maybeTimeout.tag === "Just") {
        setTimeout(() => {
          console.log(`Hiding the modal ${id}`);
          stopBackground(getBackgroundSound());
          modal.hide(id);
        }, maybeTimeout.value);
      }
    };
  };
}

export function hideModal(id) {
  return function () {
    stopBackground(getBackgroundSound());
    console.log("[Modal.js] Hide modal id: " + id);
    bootstrap.Modal.getOrCreateInstance(document.getElementById(id)).hide();
  };
}
