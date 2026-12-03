module Model.State.ValidatedState
  ( getValidatedState
  , validateFormState
  ) where

import Prelude

import Components.HtmlComponents (HtmlComponents)
import Data.Either (Either(..), either)
import Data.String (joinWith)
import Data.Tuple (Tuple(..))
import Effect (Effect)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (State, validateState)
import Model.State.StateFromHtml (getCurrentState)

-- | The shared form validation (the one the service runs for Apply) as a standard
-- | `invalid_input` error attributed to the given control id.
validateFormState :: String -> State -> Either MinsiError State
validateFormState controlId state =
  either (Left <<< InvalidInput controlId <<< joinWith "; ") Right (validateState state)

-- | Reads the form and rejects an invalid one with a standard `invalid_input` error.
getValidatedState :: String -> Effect (Tuple State HtmlComponents)
getValidatedState controlId = do
  Tuple state components <- getCurrentState
  validated <- either throwMinsiError pure (validateFormState controlId state)
  pure (Tuple validated components)
