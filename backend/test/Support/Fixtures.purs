-- | Test support: clip requests (spec: ClipRequest) and helpers to observe the
-- | job store (spec: Job) and the compute controller's decision.
module Test.Support.Fixtures
  ( validRequest
  , withRequest
  , localFileRequest
  , requestJson
  , ComputeDecision(..)
  , decide
  , subtitle
  , statusOf
  , producedOf
  , requestOf
  , jobCount
  ) where

import Prelude

import Controller.ComputeController (ComputeResponse(..), computeResponse)
import Data.Either (Either)
import Data.Map as Map
import Data.Maybe (Maybe, fromJust)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (fromString)
import Domain.ProcessStatus (ProcessStatus)
import Effect (Effect)
import Effect.Ref as Ref
import InMemoryDB (Store, lookupProcessStatus)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Source(..), State(..), Subtitle(..), WURL(..), importedLocalFilePlaceholder)
import Partial.Unsafe (unsafePartial)
import Yoga.JSON (writeJSON)

type RequestRecord =
  { cutVideo :: DurationRange
  , source :: Source
  , filename :: String
  , reverseLoop :: Boolean
  , loopbackSpeed :: Number
  , uploadLocalFile :: Boolean
  , artist :: String
  , title :: String
  , subtitles :: Array Subtitle
  , shiftVideoSync :: Milliseconds
  }

-- | A request every SubmitClipRequest precondition accepts.
validRequest :: String -> State
validRequest name = State
  { cutVideo: DurationRange { start: Milliseconds 0.0, end: Milliseconds 1000.0 }
  , source: WebURL (WURL (unsafePartial fromJust (fromString "https://www.youtube.com/watch?v=dQw4w9WgXcQ")))
  , filename: name
  , reverseLoop: false
  , loopbackSpeed: 1.0
  , uploadLocalFile: false
  , artist: "Xah Lee"
  , title: "Valid title"
  , subtitles: []
  , shiftVideoSync: Milliseconds 0.0
  }

withRequest :: String -> (RequestRecord -> RequestRecord) -> State
withRequest name f = case validRequest name of
  State r -> State (f r)

localFileRequest :: String -> State
localFileRequest name = withRequest name _ { source = LocalFile importedLocalFilePlaceholder, uploadLocalFile = true }

-- | `State` has no `Eq`; requests are compared through their JSON form.
requestJson :: State -> String
requestJson = writeJSON

subtitle :: Number -> Number -> String -> Subtitle
subtitle start end text = Subtitle
  { videoPosition: DurationRange { start: Milliseconds start, end: Milliseconds end }
  , value: text
  , font: Impact
  , fontSize: 24
  , color: White
  , screenPosition: Bottom
  }

-- | The compute controller's answer, with the diff base as JSON.
data ComputeDecision
  = Invalid
  | Busy
  | Accepted (Maybe String)

derive instance Eq ComputeDecision

instance Show ComputeDecision where
  show Invalid = "Invalid"
  show Busy = "Busy (Pending Computation)"
  show (Accepted p) = "Accepted " <> show p

decide :: Store -> Either (Array String) State -> Effect ComputeDecision
decide store parsed = toDecision <$> computeResponse store parsed
  where
  toDecision = case _ of
    InvalidInput _ -> Invalid
    PendingComputation -> Busy
    Success previous _ -> Accepted (requestJson <$> previous)

statusOf :: String -> Store -> Effect (Maybe ProcessStatus)
statusOf name store = map _.processStatus <$> lookupProcessStatus name store

producedOf :: String -> Store -> Effect (Maybe (Maybe String))
producedOf name store = map (map requestJson <<< _.producedState) <$> lookupProcessStatus name store

requestOf :: String -> Store -> Effect (Maybe (Maybe String))
requestOf name store = map (map requestJson <<< _.state) <$> lookupProcessStatus name store

jobCount :: Store -> Effect Int
jobCount store = Map.size <$> Ref.read store
