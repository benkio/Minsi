module Command.Ytdlp.Types where

import Prelude

import Data.Either (Either)
import Data.Maybe (Maybe)
import Data.Time.Duration (Milliseconds)
import Data.URL (URL)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Exception (Error)
import InMemoryDB (KillableProcess)
import Node.Stream (Readable)

newtype YtdlpInput = YtdlpInput
  { url :: URL
  , filename :: String
  , maybeStart :: Maybe Milliseconds
  , maybeEnd :: Maybe Milliseconds
  , streaming :: Boolean
  }

data YtdlpCookieSource
  = NoCookies
  | BrowserCookies String
  | CookieFile String

type YtdlpProgress =
  { percent :: Maybe Number
  , raw :: String
  }

type RawYtdlpResult =
  { stdout :: String
  , stderr :: String
  , exitCode :: Int
  , failed :: Boolean
  , command :: String
  }

type YtdlpResult = RawYtdlpResult

-- | Only the operations actually used by callers are exposed; no Execa
-- | record is fabricated for yt-dlp subprocesses.
newtype YtdlpProcess = YtdlpProcess
  { stdout :: Maybe { stream :: Readable () }
  , stderr :: Maybe { stream :: Readable () }
  , getResult :: Aff YtdlpResult
  , waitSpawned :: Aff (Either Error Int)
  , kill :: Aff Boolean
  , killForced :: Milliseconds -> Aff Boolean
  , handle :: KillableProcess
  }

type ProgressHandler = YtdlpProgress -> Effect Unit

processStdout :: YtdlpProcess -> Maybe { stream :: Readable () }
processStdout (YtdlpProcess process) = process.stdout

processGetResult :: YtdlpProcess -> Aff YtdlpResult
processGetResult (YtdlpProcess process) = process.getResult

processKillForced :: Milliseconds -> YtdlpProcess -> Aff Boolean
processKillForced timeout (YtdlpProcess process) = process.killForced timeout

-- | Return the handle created with the process so identity-based
-- | unregistration matches the registration exactly.
processKillable :: YtdlpProcess -> KillableProcess
processKillable (YtdlpProcess process) = process.handle
