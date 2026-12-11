{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Utils;

interface

uses
  System.SysUtils, System.JSON,

  Neon.Core.Persistence,
  Neon.Core.Persistence.JSON,

  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema,
  OpenAPI.Neon.Serializers;

type
  TOpenAPITestUtils = class
  public
    class function Config: INeonConfiguration;

    class function NewDocument: TOpenAPIDocument;

    class function SerializeDocument(ADocument: TOpenAPIDocument): string;
    class function SerializeSchema(ASchema: TOpenAPISchema): string;

    class procedure DeserializeIntoDocument(const AJSON: string; ADocument: TOpenAPIDocument);
    class procedure DeserializeIntoSchema(const AJSON: string; ASchema: TOpenAPISchema);

    /// <summary>
    ///   AValue.ToJSON with "/" written as "/": Delphi 11 writes it as "\/"
    /// </summary>
    class function JSONText(AValue: TJSONValue): string;

    /// <summary>
    ///   Turns each "\/" escape of a JSON text back into "/", leaving the other escapes as they are
    /// </summary>
    class function UnescapeSlashes(const AJSON: string): string;

    /// <summary>
    ///   JSON equality that ignores the order of object members (array order matters), how a number is written and
    ///   the class of a boolean (Delphi 11 parses TJSONTrue/TJSONFalse, Neon writes TJSONBool)
    /// </summary>
    class function SameJSON(A, B: TJSONValue): Boolean;

    /// <summary>
    ///   Follows APath (object member names, used as they are: no escaping) from ARoot. Nil when a member is missing
    /// </summary>
    class function Subtree(ARoot: TJSONValue; const APath: array of string): TJSONValue;
  end;

implementation

class function TOpenAPITestUtils.Config: INeonConfiguration;
begin
  Result := TOpenAPISerializer.GetNeonConfig;
end;

class function TOpenAPITestUtils.NewDocument: TOpenAPIDocument;
begin
  Result := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
end;

class function TOpenAPITestUtils.SerializeDocument(ADocument: TOpenAPIDocument): string;
begin
  Result := UnescapeSlashes(TNeon.ObjectToJSONString(ADocument, Config));
end;

class function TOpenAPITestUtils.SerializeSchema(ASchema: TOpenAPISchema): string;
begin
  Result := UnescapeSlashes(TNeon.ObjectToJSONString(ASchema, Config));
end;

class function TOpenAPITestUtils.JSONText(AValue: TJSONValue): string;
begin
  Result := UnescapeSlashes(AValue.ToJSON);
end;

class function TOpenAPITestUtils.UnescapeSlashes(const AJSON: string): string;
var
  LBuilder: TStringBuilder;
  LIndex: Integer;
begin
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

class procedure TOpenAPITestUtils.DeserializeIntoDocument(const AJSON: string; ADocument: TOpenAPIDocument);
var
  LJSON: TJSONObject;
begin
  LJSON := TJSONObject.ParseJSONValue(AJSON) as TJSONObject;
  try
    TNeon.JSONToObject(ADocument, LJSON, Config);
  finally
    LJSON.Free;
  end;
end;

class function TOpenAPITestUtils.SameJSON(A, B: TJSONValue): Boolean;
var
  LPair: TJSONPair;
  LIndex: Integer;
begin
  if (A = nil) or (B = nil) then
    Exit(A = B);

  if A is TJSONObject then
  begin
    if not (B is TJSONObject) or (TJSONObject(A).Count <> TJSONObject(B).Count) then
      Exit(False);
    for LPair in TJSONObject(A) do
      if not SameJSON(LPair.JsonValue, TJSONObject(B).GetValue(LPair.JsonString.Value)) then
        Exit(False);
    Exit(True);
  end;

  if A is TJSONArray then
  begin
    if not (B is TJSONArray) or (TJSONArray(A).Count <> TJSONArray(B).Count) then
      Exit(False);
    for LIndex := 0 to TJSONArray(A).Count - 1 do
      if not SameJSON(TJSONArray(A).Items[LIndex], TJSONArray(B).Items[LIndex]) then
        Exit(False);
    Exit(True);
  end;

  // The same number however it's written (a Double member writes 10 back as 10.0). Numbers first: up to Delphi 12
  // TJSONNumber descends from TJSONString
  if (A is TJSONNumber) or (B is TJSONNumber) then
    Exit((A is TJSONNumber) and (B is TJSONNumber) and (TJSONNumber(A).AsDouble = TJSONNumber(B).AsDouble));

  if (A is TJSONBool) or (B is TJSONBool) then
    Exit((A is TJSONBool) and (B is TJSONBool) and (TJSONBool(A).AsBoolean = TJSONBool(B).AsBoolean));

  if (A is TJSONString) or (B is TJSONString) then
    Exit((A is TJSONString) and (B is TJSONString) and (A.Value = B.Value));

  Result := (A is TJSONNull) and (B is TJSONNull);
end;

class function TOpenAPITestUtils.Subtree(ARoot: TJSONValue; const APath: array of string): TJSONValue;
var
  LName: string;
begin
  Result := ARoot;
  for LName in APath do
  begin
    if not (Result is TJSONObject) then
      Exit(nil);
    Result := TJSONObject(Result).GetValue(LName);
  end;
end;

class procedure TOpenAPITestUtils.DeserializeIntoSchema(const AJSON: string; ASchema: TOpenAPISchema);
var
  LJSON: TJSONObject;
begin
  LJSON := TJSONObject.ParseJSONValue(AJSON) as TJSONObject;
  try
    TNeon.JSONToObject(ASchema, LJSON, Config);
  finally
    LJSON.Free;
  end;
end;

end.
