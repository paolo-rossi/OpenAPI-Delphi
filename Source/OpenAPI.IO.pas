{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.IO;

interface

uses
  System.SysUtils, System.JSON,

  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   Loads and saves OpenAPI documents as JSON, so callers don't need Neon. An OpenAPI 3.0 document is upgraded to
  ///   3.1 when loaded. Errors are reported instead of only logged:
  ///   <list type="bullet">
  ///     <item>
  ///       Text that isn't a JSON object raises EOpenAPIException
  ///     </item>
  ///     <item>
  ///       A document with errors (e.g. a JSON value of the wrong type for a member, which is left unset) raises
  ///       EOpenAPILoadException, whose Errors lists them. The rest of the document is loaded anyway
  ///     </item>
  ///   </list>
  ///   Files are read as UTF-8, with or without a BOM, and written as UTF-8 without a BOM. Every call shares one Neon
  ///   configuration (TOpenAPISerializer.GetNeonConfig), built once and never changed, and has its own Neon reader or
  ///   writer, so the errors of a call are its own
  /// </summary>
  TOpenAPIIO = class
  private
    class function ReadUTF8File(const AFileName: string): string; static;
    class function ReadDocument(ADocument: TOpenAPIDocument; const AJSON: string; out AErrors: TArray<string>): Boolean; static;
  public
    /// <summary>
    ///   Creates a document from JSON text. The caller owns the result
    /// </summary>
    class function FromJSON(const AJSON: string): TOpenAPIDocument; static;

    /// <summary>
    ///   Creates a document from a JSON file. The caller owns the result
    /// </summary>
    class function FromFile(const AFileName: string): TOpenAPIDocument; static;

    /// <summary>
    ///   Reads JSON text into ADocument. Meant for a new document: what's already in ADocument is kept where the JSON
    ///   doesn't replace it
    /// </summary>
    class procedure LoadFromJSON(ADocument: TOpenAPIDocument; const AJSON: string); static;

    /// <summary>
    ///   Reads a JSON file into ADocument. See LoadFromJSON
    /// </summary>
    class procedure LoadFromFile(ADocument: TOpenAPIDocument; const AFileName: string); static;

    /// <summary>
    ///   Like LoadFromJSON, but never raises: returns False, with the problems in AErrors, when the text isn't a JSON
    ///   object or the document has errors (the rest is loaded anyway)
    /// </summary>
    class function TryLoadFromJSON(ADocument: TOpenAPIDocument; const AJSON: string;
      out AErrors: TArray<string>): Boolean; static;

    /// <summary>
    ///   The document as JSON. The caller owns the result
    /// </summary>
    class function ToJSON(ADocument: TOpenAPIDocument): TJSONObject; static;

    /// <summary>
    ///   The document as JSON text, indented when APretty is True
    /// </summary>
    class function ToJSONString(ADocument: TOpenAPIDocument; APretty: Boolean = True): string; static;

    /// <summary>
    ///   Writes the document to a JSON file, as UTF-8 without a BOM, indented when APretty is True
    /// </summary>
    class procedure SaveToFile(ADocument: TOpenAPIDocument; const AFileName: string; APretty: Boolean = True); static;
  end;

implementation

uses
  System.IOUtils,

  Neon.Core.Persistence,
  Neon.Core.Persistence.JSON,

  OpenAPI.Core.Exceptions,
  OpenAPI.Neon.Serializers;

{$IF RTLVersion < 36}
/// <summary>
///   Delphi 11 and earlier write "/" as "\/" in JSON strings: valid, but a document full of "#\/components\/schemas"
///   is hard to read. Turns each "\/" escape back into "/", leaving the other escapes ("\\" included) as they are
/// </summary>
function UnescapeSlashes(const AJSON: string): string;
var
  LBuilder: TStringBuilder;
  LIndex: Integer;
begin
  if not AJSON.Contains('\/') then
    Exit(AJSON);

  LBuilder := TStringBuilder.Create(Length(AJSON));
  try
    LIndex := 1;
    while LIndex <= Length(AJSON) do
    begin
      if (AJSON[LIndex] = '\') and (LIndex < Length(AJSON)) then
      begin
        if AJSON[LIndex + 1] <> '/' then
          LBuilder.Append(AJSON[LIndex]);
        LBuilder.Append(AJSON[LIndex + 1]);
        Inc(LIndex, 2);
      end
      else
      begin
        LBuilder.Append(AJSON[LIndex]);
        Inc(LIndex);
      end;
    end;
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;
{$ENDIF}

var
  /// <summary>
  ///   The configuration every call uses: built at unit initialization, never changed
  /// </summary>
  GConfig: INeonConfiguration;

const
  NotAnObject = 'The text is not a JSON object';

{ TOpenAPIIO }

class function TOpenAPIIO.ReadUTF8File(const AFileName: string): string;
var
  LBytes: TBytes;
  LStart: Integer;
begin
  LBytes := TFile.ReadAllBytes(AFileName);
  LStart := 0;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
    LStart := 3;
  Result := TEncoding.UTF8.GetString(LBytes, LStart, Length(LBytes) - LStart);
end;

class function TOpenAPIIO.ReadDocument(ADocument: TOpenAPIDocument; const AJSON: string;
  out AErrors: TArray<string>): Boolean;
var
  LJSON: TJSONValue;
  LReader: TNeonDeserializerJSON;
begin
  LJSON := TJSONObject.ParseJSONValue(AJSON);
  try
    if not (LJSON is TJSONObject) then
    begin
      AErrors := [NotAnObject];
      Exit(False);
    end;

    // A reader per call: its error list belongs to this load only, while the configuration is shared
    LReader := TNeonDeserializerJSON.Create(GConfig);
    try
      LReader.JSONToObject(ADocument, LJSON);
      AErrors := LReader.Errors.ToStringArray;
    finally
      LReader.Free;
    end;
    Result := True;
  finally
    LJSON.Free;
  end;
end;

class function TOpenAPIIO.FromJSON(const AJSON: string): TOpenAPIDocument;
begin
  Result := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
  try
    LoadFromJSON(Result, AJSON);
  except
    Result.Free;
    raise;
  end;
end;

class function TOpenAPIIO.FromFile(const AFileName: string): TOpenAPIDocument;
begin
  Result := FromJSON(ReadUTF8File(AFileName));
end;

class procedure TOpenAPIIO.LoadFromJSON(ADocument: TOpenAPIDocument; const AJSON: string);
var
  LErrors: TArray<string>;
begin
  if not ReadDocument(ADocument, AJSON, LErrors) then
    raise EOpenAPIException.Create(NotAnObject);

  if Length(LErrors) > 0 then
    raise EOpenAPILoadException.Create(LErrors);
end;

class procedure TOpenAPIIO.LoadFromFile(ADocument: TOpenAPIDocument; const AFileName: string);
begin
  LoadFromJSON(ADocument, ReadUTF8File(AFileName));
end;

class function TOpenAPIIO.TryLoadFromJSON(ADocument: TOpenAPIDocument; const AJSON: string;
  out AErrors: TArray<string>): Boolean;
begin
  Result := ReadDocument(ADocument, AJSON, AErrors) and (Length(AErrors) = 0);
end;

class function TOpenAPIIO.ToJSON(ADocument: TOpenAPIDocument): TJSONObject;
var
  LWriter: TNeonSerializerJSON;
begin
  LWriter := TNeonSerializerJSON.Create(GConfig);
  try
    Result := LWriter.ObjectToJSON(ADocument) as TJSONObject;
  finally
    LWriter.Free;
  end;
end;

class function TOpenAPIIO.ToJSONString(ADocument: TOpenAPIDocument; APretty: Boolean): string;
var
  LJSON: TJSONObject;
begin
  LJSON := ToJSON(ADocument);
  try
    Result := TNeon.Print(LJSON, APretty);
    {$IF RTLVersion < 36}
    Result := UnescapeSlashes(Result);
    {$ENDIF}
  finally
    LJSON.Free;
  end;
end;

class procedure TOpenAPIIO.SaveToFile(ADocument: TOpenAPIDocument; const AFileName: string; APretty: Boolean);
begin
  // TEncoding.UTF8 would write a BOM: the bytes alone are UTF-8 without one
  TFile.WriteAllBytes(AFileName, TEncoding.UTF8.GetBytes(ToJSONString(ADocument, APretty)));
end;

initialization
  GConfig := TOpenAPISerializer.GetNeonConfig;

finalization
  GConfig := nil;

end.
