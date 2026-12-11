{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Core.Validator;

interface

{$SCOPEDENUMS ON}

uses
  System.SysUtils, System.Generics.Collections,

  OpenAPI.Core.Resolver,
  OpenAPI.Model.Base,
  OpenAPI.Model.Classes;

type
  TOpenAPIIssueSeverity = (
    /// <summary>
    ///   The document breaks a rule of the OpenAPI 3.1 specification
    /// </summary>
    Error,

    /// <summary>
    ///   Something the validator couldn't check (an external reference, an unknown parameter location...)
    /// </summary>
    Warning);

  /// <summary>
  ///   A problem found in a document
  /// </summary>
  TOpenAPIIssue = record
    Severity: TOpenAPIIssueSeverity;

    /// <summary>
    ///   Where: a JSON Pointer in URI fragment form ("#/paths/~1pets/get")
    /// </summary>
    Path: string;

    Message: string;

    /// <summary>
    ///   "error #/paths/~1pets/get: ..."
    /// </summary>
    function ToString: string;
  end;

  /// <summary>
  ///   Checks a document against the rules of the OpenAPI 3.1 specification that the model can break: required
  ///   fields, valid names and keys, path templates and path parameters, unique operation ids and parameters,
  ///   security, and that every local "$ref" resolves to an object of the right kind. JSON Schema keywords inside
  ///   schemas aren't checked, except the discriminator
  /// </summary>
  TOpenAPIValidator = class
  private
    FDocument: TOpenAPIDocument;
    FResolver: TOpenAPIResolver;
    FIssues: TList<TOpenAPIIssue>;
    FOperationIds: TDictionary<string, string>;
    FHasComponents: Boolean;

    procedure Add(ASeverity: TOpenAPIIssueSeverity; const APath, AMessage: string); overload;
    procedure Add(ASeverity: TOpenAPIIssueSeverity; const APath, AFormat: string; const AArgs: array of const);
      overload;

    /// <summary>
    ///   FResolver.Follow, nil on a circular chain of references (reported where the reference is visited)
    /// </summary>
    function SafeFollow<T: TOpenAPIModelReference>(AModel: T): T;

    procedure Visit(const APath: string; AObject: TObject);
    function CheckReference(const APath: string; AObject: TObject): Boolean;
    procedure CheckComponentName(const APath: string);
    procedure CheckDocument;
    procedure CheckInfo(const APath: string; AInfo: TOpenAPIInfo);
    procedure CheckLicense(const APath: string; ALicense: TOpenAPILicense);
    procedure CheckPaths(const APath: string; APaths: TOpenAPIPathMap);
    procedure CheckPathTemplate(const APath, ATemplate: string; AItem: TOpenAPIPathItem);
    procedure CheckOperation(const APath: string; AOperation: TOpenAPIOperation);
    procedure CheckParameterList(const APath: string; AParameters: TOpenAPIParameters);
    procedure CheckParameter(const APath: string; AParameter: TOpenAPIParameter);
    procedure CheckHeader(const APath: string; AHeader: TOpenAPIHeader);
    procedure CheckResponses(const APath: string; AResponses: TOpenAPIResponseMap);
    procedure CheckTags(const APath: string; ATags: TOpenAPITags);
    procedure CheckSecurityScheme(const APath: string; AScheme: TOpenAPISecurityScheme);
    procedure CheckSecurityRequirement(const APath: string; ARequirement: TOpenAPISecurityRequirement);
  public
    constructor Create(ADocument: TOpenAPIDocument);
    destructor Destroy; override;

    /// <summary>
    ///   Checks the document: errors and warnings, in document order. Empty when there's nothing to report
    /// </summary>
    function Run: TArray<TOpenAPIIssue>;

    /// <summary>
    ///   Creates a validator, runs it and frees it
    /// </summary>
    class function Validate(ADocument: TOpenAPIDocument): TArray<TOpenAPIIssue>; static;

    /// <summary>
    ///   True when AIssues has at least one error (warnings don't count)
    /// </summary>
    class function HasErrors(const AIssues: TArray<TOpenAPIIssue>): Boolean; static;
  end;

implementation

uses
  System.RegularExpressions,

  OpenAPI.Core.Exceptions,
  OpenAPI.Core.Walker,
  OpenAPI.Model.Reference,
  OpenAPI.Model.Schema;

const
  /// <summary>
  ///   The members of an OpenAPI document: a reference into one of them must resolve. A reference elsewhere (e.g.
  ///   "#/$defs/Node" inside a schema) can't be checked against the model
  /// </summary>
  DocumentMembers: array[0..7] of string = ('components', 'paths', 'webhooks', 'info', 'servers', 'tags',
    'security', 'externalDocs');

  SeverityNames: array[TOpenAPIIssueSeverity] of string = ('error', 'warning');

{ TOpenAPIIssue }

function TOpenAPIIssue.ToString: string;
begin
  Result := Format('%s %s: %s', [SeverityNames[Severity], Path, Message]);
end;

{ TOpenAPIValidator }

constructor TOpenAPIValidator.Create(ADocument: TOpenAPIDocument);
begin
  inherited Create;
  FDocument := ADocument;
  FIssues := TList<TOpenAPIIssue>.Create;
  FOperationIds := TDictionary<string, string>.Create;
end;

destructor TOpenAPIValidator.Destroy;
begin
  FResolver.Free;
  FOperationIds.Free;
  FIssues.Free;
  inherited;
end;

procedure TOpenAPIValidator.Add(ASeverity: TOpenAPIIssueSeverity; const APath, AMessage: string);
var
  LIssue: TOpenAPIIssue;
begin
  LIssue.Severity := ASeverity;
  LIssue.Path := APath;
  LIssue.Message := AMessage;
  FIssues.Add(LIssue);
end;

procedure TOpenAPIValidator.Add(ASeverity: TOpenAPIIssueSeverity; const APath, AFormat: string;
  const AArgs: array of const);
begin
  Add(ASeverity, APath, Format(AFormat, AArgs));
end;

function TOpenAPIValidator.Run: TArray<TOpenAPIIssue>;
begin
  FIssues.Clear;
  FOperationIds.Clear;
  FreeAndNil(FResolver);
  FResolver := TOpenAPIResolver.Create(FDocument);

  FHasComponents := False;
  FResolver.ForEachObject(
    procedure(const APath: string; AObject: TObject)
    var
      LTokens: TArray<string>;
    begin
      LTokens := APath.Split(['/']);
      if (Length(LTokens) = 4) and (LTokens[1] = 'components') then
        FHasComponents := True;
    end);

  FResolver.ForEachObject(Visit);
  Result := FIssues.ToArray;
end;

class function TOpenAPIValidator.Validate(ADocument: TOpenAPIDocument): TArray<TOpenAPIIssue>;
var
  LValidator: TOpenAPIValidator;
begin
  LValidator := TOpenAPIValidator.Create(ADocument);
  try
    Result := LValidator.Run;
  finally
    LValidator.Free;
  end;
end;

class function TOpenAPIValidator.HasErrors(const AIssues: TArray<TOpenAPIIssue>): Boolean;
var
  LIssue: TOpenAPIIssue;
begin
  for LIssue in AIssues do
    if LIssue.Severity = TOpenAPIIssueSeverity.Error then
      Exit(True);
  Result := False;
end;

function TOpenAPIValidator.SafeFollow<T>(AModel: T): T;
begin
  try
    Result := FResolver.Follow<T>(AModel);
  except
    on EOpenAPIException do
      Result := nil;
  end;
end;

procedure TOpenAPIValidator.Visit(const APath: string; AObject: TObject);
begin
  CheckComponentName(APath);

  // A "$ref" object stands for its target: only the reference is checked. A schema can have other keywords next to
  // "$ref" (JSON Schema 2020-12), so it's checked as well
  if (AObject is TOpenAPIModelReference) and TOpenAPIModelReference(AObject).IsReference then
  begin
    CheckReference(APath, AObject);
    if not (AObject is TOpenAPISchema) then
      Exit;
  end;

  if AObject is TOpenAPIDocument then
    CheckDocument
  else if AObject is TOpenAPIInfo then
    CheckInfo(APath, TOpenAPIInfo(AObject))
  else if AObject is TOpenAPILicense then
    CheckLicense(APath, TOpenAPILicense(AObject))
  else if AObject is TOpenAPIServer then
  begin
    if TOpenAPIServer(AObject).Url.IsEmpty then
      Add(TOpenAPIIssueSeverity.Error, APath, 'The server has no url');
  end
  else if AObject is TOpenAPIExternalDocs then
  begin
    if TOpenAPIExternalDocs(AObject).Url.IsEmpty and not TOpenAPIExternalDocs(AObject).Description.IsNull then
      Add(TOpenAPIIssueSeverity.Error, APath, 'The external documentation has no url');
  end
  else if AObject is TOpenAPIPathMap then
    CheckPaths(APath, TOpenAPIPathMap(AObject))
  else if AObject is TOpenAPIOperation then
    CheckOperation(APath, TOpenAPIOperation(AObject))
  else if AObject is TOpenAPIParameters then
    CheckParameterList(APath, TOpenAPIParameters(AObject))
  else if AObject is TOpenAPIParameter then
    CheckParameter(APath, TOpenAPIParameter(AObject))
  else if AObject is TOpenAPIHeader then
    CheckHeader(APath, TOpenAPIHeader(AObject))
  else if AObject is TOpenAPIResponseMap then
    CheckResponses(APath, TOpenAPIResponseMap(AObject))
  else if AObject is TOpenAPIResponse then
  begin
    if TOpenAPIResponse(AObject).Description.IsEmpty then
      Add(TOpenAPIIssueSeverity.Error, APath, 'The response has no description');
  end
  else if AObject is TOpenAPITags then
    CheckTags(APath, TOpenAPITags(AObject))
  else if AObject is TOpenAPISecurityScheme then
    CheckSecurityScheme(APath, TOpenAPISecurityScheme(AObject))
  else if AObject is TOpenAPISecurityRequirement then
    CheckSecurityRequirement(APath, TOpenAPISecurityRequirement(AObject))
  else if AObject is TOpenAPISchema then
  begin
    if (TOpenAPISchema(AObject).Discriminator.Mapping.Count > 0) and
      TOpenAPISchema(AObject).Discriminator.PropertyName.IsNull then
      Add(TOpenAPIIssueSeverity.Error, APath + '/discriminator', 'The discriminator has a mapping but no propertyName');
  end;
end;

function TOpenAPIValidator.CheckReference(const APath: string; AObject: TObject): Boolean;
var
  LReference: TOpenAPIReference;
  LRef: string;
  LKey: string;
  LTarget: TObject;
  LTokens: TArray<string>;
  LMember: string;
  LInDocument: Boolean;
begin
  Result := False;
  LReference := TOpenAPIModelReference(AObject).Reference;
  LRef := LReference.GetFullReference;

  if LReference.IsExternal then
  begin
    Add(TOpenAPIIssueSeverity.Warning, APath, 'External reference not checked: %s', [LRef]);
    Exit;
  end;

  LKey := TOpenAPIResolver.NormalizeReference(LRef);
  if LKey = '' then
  begin
    Add(TOpenAPIIssueSeverity.Warning, APath, 'Reference not checked: %s', [LRef]);
    Exit;
  end;

  LTarget := FResolver.Resolve(LKey);
  if not Assigned(LTarget) then
  begin
    LTokens := LKey.Split(['/']);
    LInDocument := False;
    if Length(LTokens) > 1 then
      for LMember in DocumentMembers do
        if LTokens[1] = LMember then
          LInDocument := True;

    if LInDocument then
      Add(TOpenAPIIssueSeverity.Error, APath, 'Reference not found: %s', [LRef])
    else
      Add(TOpenAPIIssueSeverity.Warning, APath, 'Reference not checked: %s', [LRef]);
    Exit;
  end;

  if not LTarget.InheritsFrom(AObject.ClassType) then
  begin
    Add(TOpenAPIIssueSeverity.Error, APath, '%s points to a %s, not a %s',
      [LRef, LTarget.ClassName.Replace('TOpenAPI', ''), AObject.ClassName.Replace('TOpenAPI', '')]);
    Exit;
  end;

  try
    FResolver.Follow<TOpenAPIModelReference>(TOpenAPIModelReference(AObject));
  except
    on E: EOpenAPIException do
    begin
      Add(TOpenAPIIssueSeverity.Error, APath, E.Message);
      Exit;
    end;
  end;

  Result := True;
end;

procedure TOpenAPIValidator.CheckComponentName(const APath: string);
var
  LTokens: TArray<string>;
  LName: string;
begin
  LTokens := APath.Split(['/']);
  if (Length(LTokens) <> 4) or (LTokens[1] <> 'components') then
    Exit;

  LName := TOpenAPIWalker.UnescapeToken(LTokens[3]);
  if not TRegEx.IsMatch(LName, '^[a-zA-Z0-9\.\-_]+$') then
    Add(TOpenAPIIssueSeverity.Error, APath, 'Invalid component name "%s": only letters, digits, ".", "-" and "_"',
      [LName]);
end;

procedure TOpenAPIValidator.CheckDocument;
begin
  if FDocument.Openapi.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, '#', 'The document has no openapi version')
  else if not FDocument.Openapi.StartsWith('3.1.') then
    Add(TOpenAPIIssueSeverity.Warning, '#', 'The openapi version is %s: the rules checked are those of 3.1',
      [FDocument.Openapi]);

  if (FDocument.Paths.Count = 0) and (FDocument.Webhooks.Count = 0) and not FHasComponents then
    Add(TOpenAPIIssueSeverity.Error, '#', 'The document needs at least one of paths, webhooks or components');
end;

procedure TOpenAPIValidator.CheckInfo(const APath: string; AInfo: TOpenAPIInfo);
begin
  if AInfo.Title.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The info has no title');
  if AInfo.Version.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The info has no version');
end;

procedure TOpenAPIValidator.CheckLicense(const APath: string; ALicense: TOpenAPILicense);
begin
  // Not written when nothing is set
  if ALicense.Name.IsNull and ALicense.Url.IsNull and ALicense.Identifier.IsNull then
    Exit;

  if ALicense.Name.IsNull or ALicense.Name.Value.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The license has no name');
  if not ALicense.Url.IsNull and not ALicense.Identifier.IsNull then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The license has both an identifier and a url: only one is allowed');
end;

procedure TOpenAPIValidator.CheckPaths(const APath: string; APaths: TOpenAPIPathMap);
var
  LTemplates: TDictionary<string, string>;
  LPair: TPair<string, TOpenAPIPathItem>;
  LItemPath: string;
  LShape: string;
  LOther: string;
begin
  // Webhooks are keyed by name, not by path
  if APath <> '#/paths' then
    Exit;

  LTemplates := TDictionary<string, string>.Create;
  try
    for LPair in APaths do
    begin
      LItemPath := APath + '/' + TOpenAPIWalker.EscapeToken(LPair.Key);
      if not LPair.Key.StartsWith('/') then
        Add(TOpenAPIIssueSeverity.Error, LItemPath, 'The path "%s" doesn''t start with "/"', [LPair.Key]);

      // "/pets/{id}" and "/pets/{name}" are the same path
      LShape := TRegEx.Replace(LPair.Key, '\{[^}]*\}', '{}');
      if LTemplates.TryGetValue(LShape, LOther) then
        Add(TOpenAPIIssueSeverity.Error, LItemPath, 'The path "%s" is the same as "%s"', [LPair.Key, LOther])
      else
        LTemplates.Add(LShape, LPair.Key);

      CheckPathTemplate(LItemPath, LPair.Key, LPair.Value);
    end;
  finally
    LTemplates.Free;
  end;
end;

procedure TOpenAPIValidator.CheckPathTemplate(const APath, ATemplate: string; AItem: TOpenAPIPathItem);
const
  OperationNames: array[0..7] of string = ('get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace');
var
  LItem: TOpenAPIPathItem;
  LOperations: array[0..7] of TOpenAPIOperation;
  LTemplateNames: TList<string>;
  LDeclared: TList<string>;
  LMatch: TMatch;
  LIndex: Integer;
  LName: string;

  procedure CollectPathParameters(AParameters: TOpenAPIParameters);
  var
    LItem: TOpenAPIParameter;
    LParameter: TOpenAPIParameter;
  begin
    for LItem in AParameters do
    begin
      LParameter := SafeFollow<TOpenAPIParameter>(LItem);
      if Assigned(LParameter) and (LParameter.In_ = 'path') and not LDeclared.Contains(LParameter.Name) then
        LDeclared.Add(LParameter.Name);
    end;
  end;

begin
  LItem := SafeFollow<TOpenAPIPathItem>(AItem);
  if not Assigned(LItem) then
    Exit;

  LOperations[0] := LItem.Get;
  LOperations[1] := LItem.Put;
  LOperations[2] := LItem.Post;
  LOperations[3] := LItem.Delete;
  LOperations[4] := LItem.Options;
  LOperations[5] := LItem.Head;
  LOperations[6] := LItem.Patch;
  LOperations[7] := LItem.Trace;

  LTemplateNames := TList<string>.Create;
  LDeclared := TList<string>.Create;
  try
    for LMatch in TRegEx.Matches(ATemplate, '\{([^}]*)\}') do
      LTemplateNames.Add(LMatch.Groups[1].Value);

    for LIndex := Low(LOperations) to High(LOperations) do
    begin
      if not Assigned(LOperations[LIndex]) then
        Continue;

      LDeclared.Clear;
      CollectPathParameters(LItem.Parameters);
      CollectPathParameters(LOperations[LIndex].Parameters);

      for LName in LTemplateNames do
        if not LDeclared.Contains(LName) then
          Add(TOpenAPIIssueSeverity.Error, APath + '/' + OperationNames[LIndex],
            'The path parameter "%s" is not declared', [LName]);

      for LName in LDeclared do
        if not LTemplateNames.Contains(LName) then
          Add(TOpenAPIIssueSeverity.Error, APath + '/' + OperationNames[LIndex],
            'The path parameter "%s" is not in the path', [LName]);
    end;
  finally
    LDeclared.Free;
    LTemplateNames.Free;
  end;
end;

procedure TOpenAPIValidator.CheckOperation(const APath: string; AOperation: TOpenAPIOperation);
var
  LFirst: string;
begin
  if AOperation.OperationId.IsNull then
    Exit;

  if FOperationIds.TryGetValue(AOperation.OperationId.Value, LFirst) then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The operationId "%s" is also used at %s',
      [AOperation.OperationId.Value, LFirst])
  else
    FOperationIds.Add(AOperation.OperationId.Value, APath);
end;

procedure TOpenAPIValidator.CheckParameterList(const APath: string; AParameters: TOpenAPIParameters);
var
  LSeen: TList<string>;
  LIndex: Integer;
  LParameter: TOpenAPIParameter;
  LKey: string;
begin
  LSeen := TList<string>.Create;
  try
    for LIndex := 0 to AParameters.Count - 1 do
    begin
      LParameter := SafeFollow<TOpenAPIParameter>(AParameters[LIndex]);
      if not Assigned(LParameter) then
        Continue;

      LKey := LParameter.In_ + ':' + LParameter.Name;
      if LSeen.Contains(LKey) then
        Add(TOpenAPIIssueSeverity.Error, APath + '/' + LIndex.ToString,
          'The parameter "%s" in %s is listed twice', [LParameter.Name, LParameter.In_])
      else
        LSeen.Add(LKey);
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TOpenAPIValidator.CheckParameter(const APath: string; AParameter: TOpenAPIParameter);
var
  LHasSchema: Boolean;
  LHasContent: Boolean;
begin
  if AParameter.Name.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The parameter has no name');

  if AParameter.In_.IsEmpty then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The parameter "%s" has no location ("in")', [AParameter.Name])
  else if not AParameter.Location.HasValue then
    Add(TOpenAPIIssueSeverity.Warning, APath, 'The parameter "%s" has a location not in OpenAPI 3.1: "%s"',
      [AParameter.Name, AParameter.In_]);

  if (AParameter.In_ = 'path') and not (AParameter.Required.HasValue and AParameter.Required.Value) then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The path parameter "%s" must be required', [AParameter.Name]);

  LHasSchema := Assigned(AParameter.Schema) and (not AParameter.Schema.IsEmpty or AParameter.Schema.Explicit);
  LHasContent := Assigned(AParameter.Content) and (AParameter.Content.Count > 0);
  if LHasSchema and LHasContent then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The parameter "%s" has both a schema and content: only one is allowed',
      [AParameter.Name])
  else if not LHasSchema and not LHasContent then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The parameter "%s" has neither a schema nor content', [AParameter.Name]);
  if LHasContent and (AParameter.Content.Count > 1) then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The content of parameter "%s" has more than one media type',
      [AParameter.Name]);
end;

procedure TOpenAPIValidator.CheckHeader(const APath: string; AHeader: TOpenAPIHeader);
var
  LHasSchema: Boolean;
  LHasContent: Boolean;
begin
  LHasSchema := Assigned(AHeader.Schema) and (not AHeader.Schema.IsEmpty or AHeader.Schema.Explicit);
  LHasContent := Assigned(AHeader.Content) and (AHeader.Content.Count > 0);
  if LHasSchema and LHasContent then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The header has both a schema and content: only one is allowed')
  else if not LHasSchema and not LHasContent then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The header has neither a schema nor content');
  if LHasContent and (AHeader.Content.Count > 1) then
    Add(TOpenAPIIssueSeverity.Error, APath, 'The content of the header has more than one media type');
end;

procedure TOpenAPIValidator.CheckResponses(const APath: string; AResponses: TOpenAPIResponseMap);
var
  LKey: string;
begin
  // The reusable responses of the components are keyed by name, not by status code
  if APath = '#/components/responses' then
    Exit;

  for LKey in AResponses.Keys do
    if not TRegEx.IsMatch(LKey, '^(default|[1-5][0-9][0-9]|[1-5]XX)$') then
      Add(TOpenAPIIssueSeverity.Error, APath + '/' + TOpenAPIWalker.EscapeToken(LKey),
        'Invalid response code "%s": a status code, a range like 4XX, or default', [LKey]);
end;

procedure TOpenAPIValidator.CheckTags(const APath: string; ATags: TOpenAPITags);
var
  LSeen: TList<string>;
  LIndex: Integer;
  LName: string;
begin
  LSeen := TList<string>.Create;
  try
    for LIndex := 0 to ATags.Count - 1 do
    begin
      if ATags[LIndex].Name.IsNull or ATags[LIndex].Name.Value.IsEmpty then
      begin
        Add(TOpenAPIIssueSeverity.Error, APath + '/' + LIndex.ToString, 'The tag has no name');
        Continue;
      end;

      LName := ATags[LIndex].Name.Value;
      if LSeen.Contains(LName) then
        Add(TOpenAPIIssueSeverity.Error, APath + '/' + LIndex.ToString, 'The tag "%s" is listed twice', [LName])
      else
        LSeen.Add(LName);
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TOpenAPIValidator.CheckSecurityScheme(const APath: string; AScheme: TOpenAPISecurityScheme);
var
  LFlows: TOpenAPIOAuthFlows;
begin
  if not AScheme.Type_.HasValue then
  begin
    Add(TOpenAPIIssueSeverity.Error, APath, 'The security scheme has no type');
    Exit;
  end;

  case AScheme.Type_.Value of
    TSecurityScheme.ApiKey:
    begin
      if AScheme.Name.IsEmpty then
        Add(TOpenAPIIssueSeverity.Error, APath, 'The apiKey security scheme has no name');
      if not AScheme.In_.HasValue then
        Add(TOpenAPIIssueSeverity.Error, APath, 'The apiKey security scheme has no location ("in")');
    end;

    TSecurityScheme.Http:
      if AScheme.Scheme.IsEmpty then
        Add(TOpenAPIIssueSeverity.Error, APath, 'The http security scheme has no scheme');

    TSecurityScheme.OAuth2:
    begin
      LFlows := AScheme.Flows;
      if not Assigned(LFlows) or (LFlows.Implicit.IsEmpty and LFlows.Password.IsEmpty and
        LFlows.ClientCredentials.IsEmpty and LFlows.AuthorizationCode.IsEmpty) then
        Add(TOpenAPIIssueSeverity.Error, APath, 'The oauth2 security scheme has no flows')
      else
      begin
        if not LFlows.Implicit.IsEmpty and LFlows.Implicit.AuthorizationUrl.IsEmpty then
          Add(TOpenAPIIssueSeverity.Error, APath + '/flows/implicit', 'The implicit flow has no authorizationUrl');
        if not LFlows.Password.IsEmpty and LFlows.Password.TokenUrl.IsEmpty then
          Add(TOpenAPIIssueSeverity.Error, APath + '/flows/password', 'The password flow has no tokenUrl');
        if not LFlows.ClientCredentials.IsEmpty and LFlows.ClientCredentials.TokenUrl.IsEmpty then
          Add(TOpenAPIIssueSeverity.Error, APath + '/flows/clientCredentials',
            'The clientCredentials flow has no tokenUrl');
        if not LFlows.AuthorizationCode.IsEmpty then
        begin
          if LFlows.AuthorizationCode.AuthorizationUrl.IsEmpty then
            Add(TOpenAPIIssueSeverity.Error, APath + '/flows/authorizationCode',
              'The authorizationCode flow has no authorizationUrl');
          if LFlows.AuthorizationCode.TokenUrl.IsEmpty then
            Add(TOpenAPIIssueSeverity.Error, APath + '/flows/authorizationCode',
              'The authorizationCode flow has no tokenUrl');
        end;
      end;
    end;

    TSecurityScheme.OpenIdConnect:
      if AScheme.OpenIdConnectUrl.IsEmpty then
        Add(TOpenAPIIssueSeverity.Error, APath, 'The openIdConnect security scheme has no openIdConnectUrl');
  end;
end;

procedure TOpenAPIValidator.CheckSecurityRequirement(const APath: string;
  ARequirement: TOpenAPISecurityRequirement);
var
  LName: string;
begin
  for LName in ARequirement.Keys do
    if not FDocument.Components.SecuritySchemes.ContainsKey(LName) then
      Add(TOpenAPIIssueSeverity.Error, APath, 'The security scheme "%s" is not in the components', [LName]);
end;

end.
