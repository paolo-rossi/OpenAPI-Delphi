# OpenAPI for Delphi - OpenAPI 3.1 for Delphi

<br />

<p align="center">
  <img src="openapi-delphi-square.png" alt="OpenAPI Delphi Library" width="400" />
</p>

## What is OpenAPI-Delphi

**OpenAPI-Delphi** is an OpenAPI 3.1 library for [Delphi](https://www.embarcadero.com/products/delphi) that helps you to generate (and load) OpenAPI 3.1 documentation (in JSON) starting from plain Delphi classes. Delphi-OpenAPI uses the [Neon](https://github.com/paolo-rossi/delphi-neon) serialization library to transform the OpenAPI models from Delphi classes to JSON and to load a OpenAPI document into a Delphi (OpenAPI) object. Please take a look at the Demo to see OpenAPI-Delphi in action.

## General Features

- OpenAPI document generation (JSON) from a Delphi (OpenAPI) object 
- OpenAPI loading and parsing into a Delphi (OpenAPI) object (:star2: new in 2.0)
- Use plain Delphi classes to set the OpenAPI specification sections & fields
- Support for JSON Schema 2020-12, the Schema Object dialect of OpenAPI 3.1
- Support for Schema field recursion (:star2: new in 2.0)
- Full Support for enum of any type (:star2: new in 2.0)
- Use 1-line code (using the [Neon](https://github.com/paolo-rossi/delphi-neon) library) to transform from and to JSON documents
- Boolean schemas (`true`/`false`) in any schema position, e.g. `"additionalProperties": false`
- Schema keywords the model doesn't cover (`$defs`, `$id`, `if`/`then`/`else`, `unevaluatedProperties`...) are kept when a document is loaded and written back when it's saved
- Callbacks and Links, with their runtime expressions kept as written
- OpenAPI 3.0 documents are upgraded to 3.1 when they're loaded (`nullable`, boolean `exclusiveMaximum`/`exclusiveMinimum`, schema `example`)

## Loading and saving

```pascal
uses
  OpenAPI.Model.Classes, OpenAPI.IO, OpenAPI.Core.Exceptions;

var
  LDocument: TOpenAPIDocument;
begin
  LDocument := TOpenAPIIO.FromFile('petstore.json');  // or TOpenAPIIO.FromJSON(AText)
  try
    LDocument.Info.Title := 'Pet Store';
    TOpenAPIIO.SaveToFile(LDocument, 'petstore-new.json');  // or ToJSONString / ToJSON
  finally
    LDocument.Free;
  end;
end;
```

Loading raises `EOpenAPILoadException` when the document has errors (its `Errors` lists them, and the rest is loaded anyway); use `TOpenAPIIO.TryLoadFromJSON` to get the errors without an exception. OpenAPI 3.0 documents are upgraded to 3.1 on load. The Neon calls (`TNeon.JSONToObject` / `TNeon.ObjectToJSON` with `TOpenAPISerializer.GetNeonConfig`) keep working.

## Breaking changes

The latest changes break some code written for earlier versions, and change some of the JSON that is read and written:

- `TOpenAPICallback.PathItems` is now a map from the runtime expression string to the Path Item. Build callbacks with `AddCallback` and `AddPathItem`
- `TOpenAPILink.Parameters` and `TOpenAPILink.RequestBody` now hold any JSON value (`TOpenAPIAnyMap`, `TOpenAPIAny`). `TOpenAPILink.Server` is nil until set: use `SetServer`
- `TOpenAPISchema.AdditionalPropertiesAllowed` is now a shortcut for a boolean `AdditionalProperties`. It's written as `"additionalProperties"`, no longer as the non-standard `"additionalPropertiesAllowed"`, and setting it replaces any schema in `AdditionalProperties`
- Unknown schema keywords are now kept in `TOpenAPISchema.AdditionalKeywords` and written back, instead of being dropped
- Delphi 12 Athens or later is required: Delphi 10.2 to 11 are no longer supported, and the package moved to `Packages/12AndLater`
- `TOpenAPIDiscriminator.Mapping` and `TOpenAPIOAuthFlow.Scopes` are now `TOpenAPIMap<string, string>`, and `TOpenAPISecurityRequirement` descends from it. These are still `TDictionary`s, but keep the document order. Only assigning your own `TDictionary` to these properties no longer compiles
- Whole numbers in `NullDouble` members (`maximum`, `minimum`, `multipleOf`...) are written as `10`, no longer as `10.0`
- An OpenAPI 3.0 document is upgraded to 3.1 on load, so saving it writes a 3.1 document
- A JSON value of the wrong type for a boolean or numeric member is logged to Neon's error log and left unset, instead of raising `EInvalidCast`

See [Docs/Breaking-changes.md](Docs/Breaking-changes.md) for the details and before/after code.

## Delphi Compatibility
This library requires **Delphi 12 Athens** or later, and is tested with **Delphi 13 Florence**. It uses `TOrderedDictionary` (new in Delphi 12) so that a document keeps the order of its paths, schemas, properties and other maps when it's loaded and saved.

The package is `Packages/12AndLater/OpenAPI.dproj`. Delphi 11 Alexandria and older are no longer supported: use an earlier release of the library with those versions.


## Todo
- Full validation for the OpenAPI models

