{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Core.Upgrade;

interface

uses
  System.SysUtils, System.JSON;

type
  /// <summary>
  ///   Upgrades an OpenAPI 3.0 document, as JSON, to OpenAPI 3.1, the version the model describes. Only what changed
  ///   between the two versions is touched, all in Schema Objects (3.1 uses JSON Schema 2020-12):
  ///   <list type="bullet">
  ///     <item>
  ///       "nullable": true on a schema with a "type" adds "null" to the type (and to "enum", when there is one).
  ///       "nullable" is then removed. Without a "type" it had no effect in 3.0, and is just removed
  ///     </item>
  ///     <item>
  ///       A boolean "exclusiveMaximum"/"exclusiveMinimum" becomes the number in "maximum"/"minimum", which is
  ///       removed. A false one is removed
  ///     </item>
  ///     <item>
  ///       "example" (deprecated in 3.1) becomes "examples": [example]
  ///     </item>
  ///     <item>
  ///       "openapi" is set to TargetVersion
  ///     </item>
  ///   </list>
  ///   Example values ("example", "examples", "default", "enum", "const", an Example Object's "value") and "x-"
  ///   extensions are never looked into, so their content is kept as written
  /// </summary>
  TOpenAPIUpgrader = class
  public const
    /// <summary>
    ///   The version an upgraded document gets
    /// </summary>
    TargetVersion = '3.1.1';
  private
    class function IsOpaqueKey(const AKey: string): Boolean; static;
    class procedure UpgradeNode(AValue: TJSONValue); static;
    class procedure UpgradeSchema(AValue: TJSONValue); static;
    class procedure UpgradeSchemaMap(AValue: TJSONValue); static;
    class procedure UpgradeSchemaList(AValue: TJSONValue); static;
    class procedure UpgradeNullable(ASchema: TJSONObject); static;
    class procedure UpgradeExclusive(ASchema: TJSONObject; const AExclusive, ABound: string); static;
    class procedure UpgradeExample(ASchema: TJSONObject); static;
  public
    /// <summary>
    ///   True when ADocument's "openapi" is a 3.0 version (e.g. "3.0.3")
    /// </summary>
    class function IsVersion30(ADocument: TJSONObject): Boolean; static;

    /// <summary>
    ///   Upgrades ADocument in place when it's an OpenAPI 3.0 document, and returns True. Any other document is left
    ///   untouched, and False is returned
    /// </summary>
    class function Upgrade(ADocument: TJSONObject): Boolean; static;
  end;

implementation

{ TOpenAPIUpgrader }

class function TOpenAPIUpgrader.IsVersion30(ADocument: TJSONObject): Boolean;
var
  LVersion: TJSONValue;
begin
  if ADocument = nil then
    Exit(False);

  LVersion := ADocument.GetValue('openapi');
  Result := (LVersion is TJSONString) and ((LVersion.Value = '3.0') or LVersion.Value.StartsWith('3.0.'));
end;

class function TOpenAPIUpgrader.Upgrade(ADocument: TJSONObject): Boolean;
begin
  if not IsVersion30(ADocument) then
    Exit(False);

  ADocument.RemovePair('openapi').Free;
  ADocument.AddPair('openapi', TargetVersion);

  UpgradeNode(ADocument);
  Result := True;
end;

class function TOpenAPIUpgrader.IsOpaqueKey(const AKey: string): Boolean;
begin
  // Values that are data, not document structure: whatever they hold must be kept as written
  Result := AKey.StartsWith('x-') or (AKey = 'example') or (AKey = 'examples') or (AKey = 'default') or
    (AKey = 'enum') or (AKey = 'const') or (AKey = 'value');
end;

class procedure TOpenAPIUpgrader.UpgradeNode(AValue: TJSONValue);
var
  LItem: TJSONValue;
  LPair: TJSONPair;
  LKey: string;
begin
  if AValue is TJSONArray then
  begin
    for LItem in TJSONArray(AValue) do
      UpgradeNode(LItem);
    Exit;
  end;

  if not (AValue is TJSONObject) then
    Exit;

  for LPair in TJSONObject(AValue) do
  begin
    LKey := LPair.JsonString.Value;
    if IsOpaqueKey(LKey) then
      Continue;

    // Where schemas start: a parameter's, header's or media type's "schema", and components/schemas
    if LKey = 'schema' then
      UpgradeSchema(LPair.JsonValue)
    else if LKey = 'schemas' then
      UpgradeSchemaMap(LPair.JsonValue)
    else
      UpgradeNode(LPair.JsonValue);
  end;
end;

class procedure TOpenAPIUpgrader.UpgradeSchemaMap(AValue: TJSONValue);
var
  LPair: TJSONPair;
begin
  if AValue is TJSONObject then
    for LPair in TJSONObject(AValue) do
      UpgradeSchema(LPair.JsonValue);
end;

class procedure TOpenAPIUpgrader.UpgradeSchemaList(AValue: TJSONValue);
var
  LItem: TJSONValue;
begin
  if AValue is TJSONArray then
    for LItem in TJSONArray(AValue) do
      UpgradeSchema(LItem);
end;

class procedure TOpenAPIUpgrader.UpgradeSchema(AValue: TJSONValue);
const
  SchemaMaps: array[0..2] of string = ('properties', 'patternProperties', 'dependentSchemas');
  SchemaLists: array[0..3] of string = ('allOf', 'oneOf', 'anyOf', 'prefixItems');
  Schemas: array[0..9] of string = ('items', 'not', 'additionalProperties', 'contains', 'propertyNames', 'if',
    'then', 'else', 'unevaluatedItems', 'unevaluatedProperties');
var
  LSchema: TJSONObject;
  LKey: string;
begin
  // A boolean schema (or anything else that isn't an object) has nothing to upgrade
  if not (AValue is TJSONObject) then
    Exit;
  LSchema := TJSONObject(AValue);

  UpgradeNullable(LSchema);
  UpgradeExclusive(LSchema, 'exclusiveMaximum', 'maximum');
  UpgradeExclusive(LSchema, 'exclusiveMinimum', 'minimum');
  UpgradeExample(LSchema);

  for LKey in SchemaMaps do
    UpgradeSchemaMap(LSchema.GetValue(LKey));
  for LKey in SchemaLists do
    UpgradeSchemaList(LSchema.GetValue(LKey));
  for LKey in Schemas do
    UpgradeSchema(LSchema.GetValue(LKey));
end;

class procedure TOpenAPIUpgrader.UpgradeNullable(ASchema: TJSONObject);
var
  LNullable: TJSONValue;
  LIsNullable: Boolean;
  LType: TJSONValue;
  LTypes: TJSONArray;
  LEnum: TJSONValue;
  LItem: TJSONValue;
  LHasNull: Boolean;
begin
  LNullable := ASchema.GetValue('nullable');
  if LNullable = nil then
    Exit;

  LIsNullable := (LNullable is TJSONBool) and TJSONBool(LNullable).AsBoolean;
  ASchema.RemovePair('nullable').Free;

  // 3.0.3: "nullable" has no effect without an explicit "type"
  LType := ASchema.GetValue('type');
  if not LIsNullable or not (LType is TJSONString) then
    Exit;

  LTypes := TJSONArray.Create;
  LTypes.Add(LType.Value);
  LTypes.Add('null');
  ASchema.RemovePair('type').Free;
  ASchema.AddPair('type', LTypes);

  // An enum lists every allowed value: null has to be one of them
  LEnum := ASchema.GetValue('enum');
  if LEnum is TJSONArray then
  begin
    LHasNull := False;
    for LItem in TJSONArray(LEnum) do
      if LItem is TJSONNull then
        LHasNull := True;
    if not LHasNull then
      TJSONArray(LEnum).AddElement(TJSONNull.Create);
  end;
end;

class procedure TOpenAPIUpgrader.UpgradeExclusive(ASchema: TJSONObject; const AExclusive, ABound: string);
var
  LExclusive: TJSONValue;
  LIsExclusive: Boolean;
  LBound: TJSONValue;
begin
  // 3.0: a boolean modifier of maximum/minimum. 3.1: the bound itself
  LExclusive := ASchema.GetValue(AExclusive);
  if not (LExclusive is TJSONBool) then
    Exit;

  LIsExclusive := TJSONBool(LExclusive).AsBoolean;
  ASchema.RemovePair(AExclusive).Free;

  LBound := ASchema.GetValue(ABound);
  if LIsExclusive and (LBound is TJSONNumber) then
  begin
    ASchema.AddPair(AExclusive, LBound.Clone as TJSONValue);
    ASchema.RemovePair(ABound).Free;
  end;
end;

class procedure TOpenAPIUpgrader.UpgradeExample(ASchema: TJSONObject);
var
  LPair: TJSONPair;
  LExamples: TJSONArray;
begin
  if (ASchema.GetValue('example') = nil) or (ASchema.GetValue('examples') <> nil) then
    Exit;

  LPair := ASchema.RemovePair('example');
  try
    LExamples := TJSONArray.Create;
    LExamples.AddElement(LPair.JsonValue.Clone as TJSONValue);
    ASchema.AddPair('examples', LExamples);
  finally
    LPair.Free;
  end;
end;

end.
