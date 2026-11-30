module Domain.ProcessStatus where

import Prelude

data ProcessStatus
  = Pending String
  | PendingProgress String Number
  | Succeed
  | LocalFileUploaded String
  | Failed String

derive instance Eq ProcessStatus

instance Show ProcessStatus where
  show (Pending _) = "Pending"
  show (PendingProgress _ _) = "Pending"
  show Succeed = "Succeed"
  show (LocalFileUploaded _) = "LocalFileUploaded"
  show (Failed _) = "Failed"

isFinished :: ProcessStatus -> Boolean
isFinished (Pending _) = false
isFinished (PendingProgress _ _) = false
isFinished _ = true
