module Components.FileTransfer
  ( downloadTextFile
  , readFileText
  ) where

import Prelude

import Effect (Effect)
import Effect.Aff (Aff)
import Promise (Promise)
import Promise.Aff (toAffE)
import Web.File.File (File)

-- | Offers the text to the browser as a file download.
foreign import downloadTextFile :: String -> String -> Effect Unit

foreign import readFileTextImpl :: File -> Effect (Promise String)

readFileText :: File -> Aff String
readFileText file = toAffE (readFileTextImpl file)
