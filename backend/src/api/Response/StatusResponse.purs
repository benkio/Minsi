module Response.StatusResponse where

import Contracts.Api (StatusResponse)
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))

buildResponse :: ProcessStatus -> StatusResponse
buildResponse (Failed e) = { status: "Failed", description: e, progress: Nothing }
buildResponse (LocalFileUploaded f) = { status: "LocalFileUploaded", description: f, progress: Nothing }
buildResponse Succeed = { status: "Succeed", description: "", progress: Nothing }
buildResponse (Pending description progress) = { status: "Pending", description, progress }
