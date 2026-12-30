-- | The `fc-list` command: lists the fonts known to fontconfig.
module Command.FcList (fcListOutput) where

import Prelude

import Effect (Effect)
import Effect.Console (log)
import Node.Buffer (toString)
import Node.ChildProcess (execSync)
import Node.Encoding (Encoding(..))

-- | Raw `fc-list` output, one font per line. Throws when the command fails.
fcListOutput :: Effect String
fcListOutput = do
  log "Execute Command: fc-list"
  execSync "fc-list" >>= toString UTF8
