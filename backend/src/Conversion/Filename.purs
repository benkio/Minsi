module Conversion.Filename where

import Prelude

import Data.Array (any, dropWhile, takeWhile)
import Data.Char (toCharCode)
import Data.String.CodeUnits (fromCharArray, toCharArray)

extractFileExt :: String -> String
extractFileExt = fromCharArray <<< dropWhile (_ /= '.') <<< toCharArray

extractBaseName :: String -> String
extractBaseName = fromCharArray <<< takeWhile (_ /= '.') <<< toCharArray

buildUploadedFilename :: String -> String -> String
buildUploadedFilename baseName fileExt = baseName <> "_uploaded" <> fileExt

-- | Is the client-supplied upload file name a plain, safe file name? It must
-- | be non-empty, contain no path separators (`/` or `\`), no `.` or `..`
-- | segment, no control or escape characters and a non-empty base name (the
-- | part before the first dot), so `.hidden.mp4` and `.mp4` are rejected.
isSafeFileName :: String -> Boolean
isSafeFileName name =
  name /= ""
    && name /= "."
    && name /= ".."
    && extractBaseName name /= ""
    && not (any isUnsafeChar (toCharArray name))
  where
  isUnsafeChar c =
    c == '/' || c == '\\' || isControl (toCharCode c)
  isControl code = code < 32 || (code >= 127 && code <= 159)
