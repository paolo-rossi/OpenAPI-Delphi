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
    ///   JSON equality that ignores the order of object members (array order matters) and how a number is written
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
  Result := TNeon.ObjectToJSONString(ADocument, Config);
end;

class function TOpenAPITestUtils.SerializeSchema(ASchema: TOpenAPISchema): string;
begin
  Result := TNeon.ObjectToJSONString(ASchema, Config);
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

  // The same number however it's written (a Double member writes 10 back as 10.0)
  if (A is TJSONNumber) and (B is TJSONNumber) then
    Exit(TJSONNumber(A).AsDouble = TJSONNumber(B).AsDouble);

  Result := (A.ClassType = B.ClassType) and (A.ToJSON = B.ToJSON);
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
