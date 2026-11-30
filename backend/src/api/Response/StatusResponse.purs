module Response.StatusResponse where

import Data.Maybe (Maybe(..))
import Contracts.Api (StatusResponse)
import Domain.ProcessStatus (ProcessStatus(..))

buildResponse :: ProcessStatus -> StatusResponse
buildResponse (Failed e) = { status: "Failed", description: e, progress: Nothing }
buildResponse (LocalFileUploaded f) = { status: "LocalFileUploaded", description: f, progress: Nothing }
buildResponse Succeed = { status: "Succeed", description: "", progress: Nothing }
buildResponse (Pending description) = { status: "Pending", description: description, progress: Nothing }
buildResponse (PendingProgress description percent) = { status: "Pending", description: description, progress: Just percent }
