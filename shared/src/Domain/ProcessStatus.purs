module Domain.ProcessStatus where

import Prelude

import Data.Maybe (Maybe(..))

data ProcessStatus
  = Pending String (Maybe Number)
  | Succeed
  | LocalFileUploaded String
  | Failed String

derive instance Eq ProcessStatus

instance Show ProcessStatus where
  show (Pending _ _) = "Pending"
  show Succeed = "Succeed"
  show (LocalFileUploaded _) = "LocalFileUploaded"
  show (Failed _) = "Failed"

-- | A pending step that has no progress to report.
pending :: String -> ProcessStatus
pending description = Pending description Nothing

isFinished :: ProcessStatus -> Boolean
isFinished (Pending _ _) = false
isFinished _ = true
