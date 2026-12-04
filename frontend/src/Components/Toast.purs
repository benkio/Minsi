module Components.Toast where

import Prelude
import Effect (Effect)

foreign import showToast :: String -> Boolean -> String -> Effect Unit

-- | Success toast with an action button (message, button label, action), e.g. "Undo".
foreign import showActionToast :: String -> String -> Effect Unit -> Effect Unit

-- | Auto-hiding success toast.
showSuccessToast :: String -> Effect Unit
showSuccessToast msg = showToast "success" false msg

-- | Error toast (sticky when it needs attention).
showErrorToast :: Boolean -> String -> Effect Unit
showErrorToast sticky msg = showToast "error" sticky msg

-- | Critical error toast: modal-style layout, stays until closed.
showCriticalToast :: String -> Effect Unit
showCriticalToast msg = showToast "critical" true msg
