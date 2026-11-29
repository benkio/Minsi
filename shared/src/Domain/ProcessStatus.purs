module Domain.ProcessStatus where

import Prelude

import Data.Maybe (Maybe(..))

data ProcessStatus
  = Pending String
  | Succeed
  | LocalFileUploaded String
  | Failed String
  | Cancelled

derive instance Eq ProcessStatus

instance Show ProcessStatus where
  show (Pending _) = "Pending"
  show Succeed = "Succeed"
  show (LocalFileUploaded _) = "LocalFileUploaded"
  show (Failed _) = "Failed"
  show Cancelled = "Cancelled"

isFinished :: ProcessStatus -> Boolean
isFinished (Pending _) = false
isFinished _ = true

-- | Decode the status string used by the JSON API back into a ProcessStatus.
-- | Matches `buildResponse` on the backend and `show` for stateless statuses.
statusFromResponse :: forall r. { status :: String, description :: String | r } -> Maybe ProcessStatus
statusFromResponse { status: "Pending", description } = Just (Pending description)
statusFromResponse { status: "Succeed" } = Just Succeed
statusFromResponse { status: "LocalFileUploaded", description } = Just (LocalFileUploaded description)
statusFromResponse { status: "Failed", description } = Just (Failed description)
statusFromResponse { status: "Cancelled" } = Just Cancelled
statusFromResponse _ = Nothing
