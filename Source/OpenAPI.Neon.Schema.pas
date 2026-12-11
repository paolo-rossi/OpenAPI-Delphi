{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Neon.Schema;

interface

uses
  System.SysUtils, System.Rtti, System.JSON, System.Generics.Collections,

  Neon.Core.Persistence,

  OpenAPI.Model.Schema,
  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   Builds OpenAPI schemas from Delphi types with Neon's JSON Schema generator, so the schema model stays free of
  ///   Neon. The generated schema is read into the model: Type_, Properties, Items... are filled, as for a schema
  ///   loaded from a document. A type that refers to itself (directly or through other types) is described once in
  ///   the document's components, and the references point there ("#/components/schemas/..."): Neon's own "$defs"
  ///   would not resolve inside an OpenAPI document
  /// </summary>
  /// <remarks>
  ///   AConfig is the Neon configuration the application serializes the type with (member case, visibility,
  ///   ignored members...), so the schema describes the JSON the application actually writes. Nil means
  ///   TNeonConfiguration.Camel. A component schema with the same name as a referenced type is replaced
  /// </remarks>
  TOpenAPISchemaGenerator = class
  private
    class function ComponentName(const ADefName, AReserved: string): string; static;
    class procedure RewriteRefs(AJSON: TJSONValue; AMap: TDictionary<string, string>); static;
    class procedure Generate(ASchema: TOpenAPISchema; AType: TRttiType; AComponents: TOpenAPIComponents;
      const AConfig: INeonConfiguration; const ATargetName: string); static;
  public
    /// <summary>
    ///   Adds (or replaces) the component schema AName, describing AClass. Reference it with
    ///   SetSchemaReference(AName)
    /// </summary>
    class function AddClass(AComponents: TOpenAPIComponents; const AName: string; AClass: TClass;
      const AConfig: INeonConfiguration = nil): TOpenAPISchema; static;

    /// <summary>
    ///   Adds (or replaces) the component schema AName, describing AType
    /// </summary>
    class function AddType(AComponents: TOpenAPIComponents; const AName: string; AType: TRttiType;
      const AConfig: INeonConfiguration = nil): TOpenAPISchema; static;

    /// <summary>
    ///   Fills ASchema (e.g. a parameter's or a media type's) with the schema of AClass. AComponents holds the types
    ///   that refer to themselves: it can be nil only when AClass has none
    /// </summary>
    class procedure FillFromClass(ASchema: TOpenAPISchema; AClass: TClass; AComponents: TOpenAPIComponents;
      const AConfig: INeonConfiguration = nil); static;

    /// <summary>
    ///   Fills ASchema with the schema of AType. See FillFromClass
    /// </summary>
    class procedure FillFromType(ASchema: TOpenAPISchema; AType: TRttiType; AComponents: TOpenAPIComponents;
      const AConfig: INeonConfiguration = nil); static;

    /// <summary>
    ///   Reads a JSON schema into ASchema, as when loading a document. Raises EOpenAPILoadException if the JSON has
    ///   errors (the rest is loaded anyway)
    /// </summary>
    class procedure LoadJSON(ASchema: TOpenAPISchema; AJSON: TJSONValue); overload; static;

    /// <summary>
    ///   Reads JSON schema text into ASchema. Raises EOpenAPIException if the text isn't JSON
    /// </summary>
    class procedure LoadJSON(ASchema: TOpenAPISchema; const AJSON: string); overload; static;
  end;

implementation

uses
  Neon.Core.Types,
  Neon.Core.Persistence.JSON,
  Neon.Core.Persistence.JSON.Schema,

  OpenAPI.Core.Exceptions,
  OpenAPI.Neon.Serializers;

const
  DefsPrefix = '#/$defs/';
  ComponentsPrefix = '#/components/schemas/';

var
  /// <summary>
  ///   The OpenAPI configuration LoadJSON reads with: built at unit initialization, never changed
  /// </summary>
  GConfig: INeonConfiguration;

/// <summary>
///   A JSON Pointer token decoded: "~1" is "/", "~0" is "~"
/// </summary>
function DecodeToken(const AToken: string): string;
begin
  Result := AToken.Replace('~1', '/').Replace('~0', '~');
end;

{ TOpenAPISchemaGenerator }

class function TOpenAPISchemaGenerator.ComponentName(const ADefName, AReserved: string): string;
var
  LIndex: Integer;
begin
  // Component names must match ^[a-zA-Z0-9.\-_]+$: a generic type's name ("TList<Unit.TNode>") doesn't
  Result := ADefName;
  for LIndex := 1 to Length(Result) do
    if not CharInSet(Result[LIndex], ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_']) then
      Result[LIndex] := '_';

  // The name the caller chose for the root schema is taken
  if Result = AReserved then
    Result := Result + '_';
end;

class procedure TOpenAPISchemaGenerator.RewriteRefs(AJSON: TJSONValue; AMap: TDictionary<string, string>);
var
  LPair: TJSONPair;
  LItem: TJSONValue;
  LTarget: string;
begin
  if AJSON is TJSONObject then
  begin
    for LPair in TJSONObject(AJSON) do
      if (LPair.JsonString.Value = '$ref') and (LPair.JsonValue is TJSONString) and
        LPair.JsonValue.Value.StartsWith(DefsPrefix) then
      begin
        if AMap.TryGetValue(DecodeToken(LPair.JsonValue.Value.Substring(Length(DefsPrefix))), LTarget) then
          LPair.JsonValue := TJSONString.Create(ComponentsPrefix + LTarget);
      end
      else
        RewriteRefs(LPair.JsonValue, AMap);
  end
  else if AJSON is TJSONArray then
    for LItem in TJSONArray(AJSON) do
      RewriteRefs(LItem, AMap);
end;

class procedure TOpenAPISchemaGenerator.Generate(ASchema: TOpenAPISchema; AType: TRttiType;
  AComponents: TOpenAPIComponents; const AConfig: INeonConfiguration; const ATargetName: string);
var
  LConfig: INeonConfiguration;
  LRoot: TJSONObject;
  LBody: TJSONObject;
  LDefsPair: TJSONPair;
  LDefs: TJSONObject;
  LPair: TJSONPair;
  LMap: TDictionary<string, string>;
  LRootDef: string;
  LName: string;
begin
  LConfig := AConfig;
  if not Assigned(LConfig) then
    LConfig := TNeonConfiguration.Camel;

  // A fragment for 2020-12, the dialect of OpenAPI 3.1: no "$schema"
  LRoot := TNeonSchemaGenerator.TypeToJSONSchema(AType,
    TNeonSchemaConfiguration.Wrap(LConfig).SetVersion(TNeonJSchemaVersion.Draft2020_12).SetEmitSchemaURI(False));
  LMap := TDictionary<string, string>.Create;
  LDefsPair := nil;
  try
    LDefsPair := LRoot.RemovePair('$defs');
    LDefs := nil;
    if Assigned(LDefsPair) then
      LDefs := LDefsPair.JsonValue as TJSONObject;

    if Assigned(LDefs) and not Assigned(AComponents) then
      raise EOpenAPIException.CreateFmt('%s refers to itself: its schema needs the components to describe the ' +
        'referenced types', [AType.Name]);

    // A type that refers to itself is generated as a bare reference to its definition
    LRootDef := '';
    if Assigned(LDefs) and (LRoot.Count = 1) and (LRoot.GetValue('$ref') is TJSONString) and
      LRoot.GetValue('$ref').Value.StartsWith(DefsPrefix) then
      LRootDef := DecodeToken(LRoot.GetValue('$ref').Value.Substring(Length(DefsPrefix)));

    if Assigned(LDefs) then
      for LPair in LDefs do
        if (ATargetName <> '') and (LPair.JsonString.Value = LRootDef) then
          LMap.Add(LPair.JsonString.Value, ATargetName)
        else
          LMap.Add(LPair.JsonString.Value, ComponentName(LPair.JsonString.Value, ATargetName));

    // For a component, the root's definition is the component itself, not a reference to a second copy
    if (ATargetName <> '') and (LRootDef <> '') then
    begin
      LBody := LDefs.GetValue(LRootDef).Clone as TJSONObject;
      LRoot.Free;
      LRoot := LBody;
    end;

    RewriteRefs(LRoot, LMap);

    if Assigned(LDefs) then
      for LPair in LDefs do
      begin
        if (ATargetName <> '') and (LPair.JsonString.Value = LRootDef) then
          Continue;

        RewriteRefs(LPair.JsonValue, LMap);
        LName := LMap[LPair.JsonString.Value];
        AComponents.Schemas.Remove(LName);
        LoadJSON(AComponents.AddSchema(LName), LPair.JsonValue);
      end;

    LoadJSON(ASchema, LRoot);
  finally
    LDefsPair.Free;
    LMap.Free;
    LRoot.Free;
  end;
end;

class function TOpenAPISchemaGenerator.AddClass(AComponents: TOpenAPIComponents; const AName: string;
  AClass: TClass; const AConfig: INeonConfiguration): TOpenAPISchema;
begin
  Result := AddType(AComponents, AName, TRttiContext.Create.GetType(AClass), AConfig);
end;

class function TOpenAPISchemaGenerator.AddType(AComponents: TOpenAPIComponents; const AName: string;
  AType: TRttiType; const AConfig: INeonConfiguration): TOpenAPISchema;
begin
  if not Assigned(AComponents) then
    raise EOpenAPIException.Create('AddType needs the components to add the schema to');

  // Replaced, not merged with what was there
  AComponents.Schemas.Remove(AName);
  Result := AComponents.AddSchema(AName);
  Generate(Result, AType, AComponents, AConfig, AName);
end;

class procedure TOpenAPISchemaGenerator.FillFromClass(ASchema: TOpenAPISchema; AClass: TClass;
  AComponents: TOpenAPIComponents; const AConfig: INeonConfiguration);
begin
  FillFromType(ASchema, TRttiContext.Create.GetType(AClass), AComponents, AConfig);
end;

class procedure TOpenAPISchemaGenerator.FillFromType(ASchema: TOpenAPISchema; AType: TRttiType;
  AComponents: TOpenAPIComponents; const AConfig: INeonConfiguration);
begin
  Generate(ASchema, AType, AComponents, AConfig, '');
end;

class procedure TOpenAPISchemaGenerator.LoadJSON(ASchema: TOpenAPISchema; AJSON: TJSONValue);
var
  LReader: TNeonDeserializerJSON;
  LErrors: TArray<string>;
begin
  // A reader per call, so its errors are this call's only
  LReader := TNeonDeserializerJSON.Create(GConfig);
  try
    LReader.JSONToObject(ASchema, AJSON);
    LErrors := LReader.Errors.ToStringArray;
  finally
    LReader.Free;
  end;

  if Length(LErrors) > 0 then
    raise EOpenAPILoadException.Create(LErrors);
end;

class procedure TOpenAPISchemaGenerator.LoadJSON(ASchema: TOpenAPISchema; const AJSON: string);
var
  LJSON: TJSONValue;
begin
  LJSON := TJSONObject.ParseJSONValue(AJSON);
  if not Assigned(LJSON) then
    raise EOpenAPIException.Create('The text is not JSON');
  try
    LoadJSON(ASchema, LJSON);
  finally
    LJSON.Free;
  end;
end;

initialization
  GConfig := TOpenAPISerializer.GetNeonConfig;

finalization
  GConfig := nil;

end.
