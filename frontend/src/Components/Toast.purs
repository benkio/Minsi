module Components.Toast where

import Prelude

import Data.Array (any)
import Data.Maybe (Maybe(..), isJust)
import Data.Nullable (Nullable, toNullable)
import Data.String (Pattern(..), split, stripPrefix)
import Effect (Effect)

-- | One line of a toast message; links open in a new tab.
type ToastLine = { text :: String, isLink :: Boolean }

-- | Everything the DOM side needs to render a toast. An empty `className`,
-- | `role` or `ariaLive` means the template's own markup is left alone.
type ToastPlan =
  { templateId :: String
  , className :: String
  , role :: String
  , ariaLive :: String
  , lines :: Array ToastLine
  , autohide :: Boolean
  , delay :: Int
  }

type ToastAction = { label :: String, run :: Effect Unit }

foreign import _show :: ToastPlan -> Nullable ToastAction -> Effect Unit

-- | Messages are separated by `<br>`; lines that are http(s) URLs become links.
messageLines :: String -> Array ToastLine
messageLines message = (\text -> { text, isLink: isUrl text }) <$> split (Pattern "<br>") message
  where
  isUrl text = any (\scheme -> isJust (stripPrefix (Pattern scheme) text)) [ "http://", "https://" ]

-- | kind: "success" | "error" | "critical". Sticky toasts and critical ones
-- | stay until closed; the others auto-hide (later when they carry an action).
toastPlan :: String -> Boolean -> String -> Boolean -> ToastPlan
toastPlan kind sticky message hasAction =
  { templateId: if critical then "minsiCriticalToastTemplate" else "minsiToastTemplate"
  , className: if critical then "" else if isError then "text-bg-danger" else "text-bg-success"
  , role: if critical then "" else if isError then "alert" else "status"
  , ariaLive: if critical then "" else if isError then "assertive" else "polite"
  , lines: messageLines message
  , autohide: not (sticky || critical)
  , delay: if hasAction then 8000 else 5000
  }
  where
  critical = kind == "critical"
  isError = kind == "error"

showToast :: String -> Boolean -> String -> Effect Unit
showToast kind sticky message = _show (toastPlan kind sticky message false) (toNullable Nothing)

-- | Success toast with an action button (message, button label, action), e.g. "Undo".
showActionToast :: String -> String -> Effect Unit -> Effect Unit
showActionToast message label run =
  _show (toastPlan "success" false message true) (toNullable (Just { label, run }))

-- | Auto-hiding success toast.
showSuccessToast :: String -> Effect Unit
showSuccessToast msg = showToast "success" false msg

-- | Error toast (sticky when it needs attention).
showErrorToast :: Boolean -> String -> Effect Unit
showErrorToast sticky msg = showToast "error" sticky msg

-- | Critical error toast: modal-style layout, stays until closed.
showCriticalToast :: String -> Effect Unit
showCriticalToast msg = showToast "critical" true msg
