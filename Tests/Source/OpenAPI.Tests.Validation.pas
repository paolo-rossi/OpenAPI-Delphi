{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Validation;

interface

uses
  System.SysUtils, System.IOUtils, System.Generics.Collections, DUnitX.TestFramework,

  OpenAPI.Core.Exceptions,
  OpenAPI.Core.Walker,
  OpenAPI.Core.Resolver,
  OpenAPI.Core.Validator,
  OpenAPI.IO,
  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema;

type
  /// <summary>
  ///   The document walker and the "$ref" resolver
  /// </summary>
  [TestFixture]
  [Category('validation')]
  TTestOpenAPIWalkerResolver = class(TObject)
  private
    FDocument: TOpenAPIDocument;
    procedure Load(const AJSON: string);
  public
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestWalkerPaths;

    [Test]
    procedure TestWalkerCallbackPathItems;

    [Test]
    procedure TestResolveComponent;

    [Test]
    procedure TestResolvePercentEncoded;

    [Test]
    procedure TestFollowChain;

    [Test]
    procedure TestFollowCircularRaises;

    [Test]
    procedure TestRefresh;

    [Test]
    procedure TestUnusedComponents;

    [Test]
    procedure TestFind;
  end;

  /// <summary>
  ///   TOpenAPIValidator: no issue for a valid document (and the repository samples), one issue per broken rule
  /// </summary>
  [TestFixture]
  [Category('validation')]
  TTestOpenAPIValidator = class(TObject)
  private
    /// <summary>
    ///   Loads the document and validates it
    /// </summary>
    function Issues(const AJSON: string): TArray<TOpenAPIIssue>;

    /// <summary>
    ///   Checks that AIssues has an issue of that severity at APath whose message contains AText
    /// </summary>
    procedure AssertIssue(const AIssues: TArray<TOpenAPIIssue>; ASeverity: TOpenAPIIssueSeverity;
      const APath, AText: string);

    function Describe(const AIssues: TArray<TOpenAPIIssue>): string;
  public
    [Test]
    procedure TestValidDocument;

    [Test]
    procedure TestSamplesHaveNoErrors;

    [Test]
    procedure TestRequiredInfo;

    [Test]
    procedure TestEmptyDocument;

    [Test]
    procedure TestPathMustStartWithSlash;

    [Test]
    procedure TestEquivalentPaths;

    [Test]
    procedure TestPathParameterNotDeclared;

    [Test]
    procedure TestPathParameterNotInPath;

    [Test]
    procedure TestDuplicateOperationId;

    [Test]
    procedure TestDuplicateParameter;

    [Test]
    procedure TestParameterSchemaAndContent;

    [Test]
    procedure TestResponseRules;

    [Test]
    procedure TestReferenceNotFound;

    [Test]
    procedure TestReferenceWrongKind;

    [Test]
    procedure TestCircularReference;

    [Test]
    procedure TestUncheckedReferencesAreWarnings;

    [Test]
    procedure TestSecurityRules;

    [Test]
    procedure TestComponentName;

    [Test]
    procedure TestDiscriminatorWithoutPropertyName;

    [Test]
    procedure TestLicenseAndTags;
  end;

implementation

const
  Head = '{"openapi":"3.1.0","info":{"title":"t","version":"1"}';
  Ok = '"responses":{"200":{"description":"ok"}}';

  ValidDoc =
    '{"openapi":"3.1.0","info":{"title":"Pets","version":"1","license":{"name":"MIT","identifier":"MIT"}},' +
    '"servers":[{"url":"https://api.example.com"}],"security":[{"key":[]}],"tags":[{"name":"pets"}],' +
    '"paths":{"/pets/{id}":{"parameters":[{"$ref":"#/components/parameters/Id"}],' +
    '"get":{"operationId":"getPet","tags":["pets"],"responses":{"200":{"description":"ok","content":{' +
    '"application/json":{"schema":{"$ref":"#/components/schemas/Pet"}}}},' +
    '"4XX":{"$ref":"#/components/responses/Error"},"default":{"description":"e"}}},' +
    '"delete":{"operationId":"deletePet","parameters":[{"name":"force","in":"query","schema":{"type":"boolean"}}],' +
    '"responses":{"204":{"description":"gone"}}}}},' +
    '"components":{"schemas":{"Pet":{"type":"object","required":["id"],"properties":{"id":{"type":"integer"},' +
    '"next":{"$ref":"#/components/schemas/Pet"}},"discriminator":{"propertyName":"kind"}}},' +
    '"parameters":{"Id":{"name":"id","in":"path","required":true,"schema":{"type":"integer"}}},' +
    '"responses":{"Error":{"description":"error"}},' +
    '"securitySchemes":{"key":{"type":"apiKey","name":"X-Key","in":"header"},' +
    '"oauth":{"type":"oauth2","flows":{"clientCredentials":{"tokenUrl":"https://example.com/token","scopes":{}}}}}}}';

function SamplesDir: string;

  function FindUpwards(const AStart: string): string;
  var
    LDir: string;
  begin
    Result := '';
    LDir := AStart;
    while LDir <> '' do
    begin
      if TDirectory.Exists(TPath.Combine(LDir, 'Demos\Data\samples')) then
        Exit(TPath.Combine(LDir, 'Demos\Data\samples'));
      if TPath.GetDirectoryName(LDir) = LDir then
        Exit;
      LDir := TPath.GetDirectoryName(LDir);
    end;
  end;

begin
  Result := FindUpwards(TPath.GetDirectoryName(ParamStr(0)));
  if Result = '' then
    Result := FindUpwards(GetCurrentDir);
end;

{ TTestOpenAPIWalkerResolver }

procedure TTestOpenAPIWalkerResolver.Load(const AJSON: string);
begin
  FreeAndNil(FDocument);
  FDocument := TOpenAPIIO.FromJSON(AJSON);
end;

procedure TTestOpenAPIWalkerResolver.TearDown;
begin
  FreeAndNil(FDocument);
end;

procedure TTestOpenAPIWalkerResolver.TestWalkerPaths;
var
  LPaths: TList<string>;
begin
  Load(ValidDoc);
  LPaths := TList<string>.Create;
  try
    TOpenAPIWalker.Run(FDocument,
      procedure(const APath: string; AObject: TObject)
      begin
        LPaths.Add(APath);
      end);

    Assert.AreEqual('#', LPaths[0]);
    Assert.IsTrue(LPaths.Contains('#/paths/~1pets~1{id}/get/responses/200/content/application~1json/schema'));
    Assert.IsTrue(LPaths.Contains('#/paths/~1pets~1{id}/delete/parameters/0'));
    Assert.IsTrue(LPaths.Contains('#/components/schemas/Pet/properties/next'));
    Assert.IsTrue(LPaths.Contains('#/components/securitySchemes/oauth/flows/clientCredentials'));
    // Parents come before their children
    Assert.IsTrue(LPaths.IndexOf('#/components/schemas/Pet') < LPaths.IndexOf('#/components/schemas/Pet/properties'));
  finally
    LPaths.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestWalkerCallbackPathItems;
var
  LResolver: TOpenAPIResolver;
begin
  Load(Head + ',"paths":{"/subscribe":{"post":{' + Ok + ',"callbacks":{"onEvent":{' +
    '"{$request.body#/url}":{"post":{' + Ok + '}}}}}}}}');
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    Assert.IsNotNull(LResolver.Resolve<TOpenAPIOperation>(
      '#/paths/~1subscribe/post/callbacks/onEvent/{$request.body#~1url}/post'));
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestResolveComponent;
var
  LResolver: TOpenAPIResolver;
begin
  Load(ValidDoc);
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    Assert.AreSame(FDocument.Components.Schemas['Pet'], LResolver.Resolve<TOpenAPISchema>('#/components/schemas/Pet'));
    Assert.AreSame(FDocument.Components.Schemas['Pet'], LResolver.Resolve('#/components/schemas/Pet'));
    // Not a parameter, not there, not local
    Assert.IsNull(LResolver.Resolve<TOpenAPIParameter>('#/components/schemas/Pet'));
    Assert.IsNull(LResolver.Resolve('#/components/schemas/Missing'));
    Assert.IsNull(LResolver.Resolve('pets.json#/Pet'));

    Assert.AreEqual('#/components/schemas/Pet', LResolver.PathOf(FDocument.Components.Schemas['Pet']));
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestResolvePercentEncoded;
var
  LResolver: TOpenAPIResolver;
begin
  Load(ValidDoc);
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    // In a URI fragment "{" and "}" are percent-encoded
    Assert.AreSame(FDocument.Paths['/pets/{id}'].Get, LResolver.Resolve('#/paths/~1pets~1%7Bid%7D/get'));
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestFollowChain;
var
  LResolver: TOpenAPIResolver;
  LParameter: TOpenAPIParameter;
begin
  Load(Head + ',"paths":{"/a":{"get":{"parameters":[{"$ref":"#/components/parameters/A"}],' + Ok + '}}},' +
    '"components":{"parameters":{"A":{"$ref":"#/components/parameters/B"},' +
    '"B":{"name":"b","in":"query","schema":{}}}}}');
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    LParameter := LResolver.Follow<TOpenAPIParameter>(FDocument.Paths['/a'].Get.Parameters[0]);
    Assert.AreSame(FDocument.Components.Parameters['B'], LParameter);

    // Not a reference: itself
    Assert.AreSame(LParameter, LResolver.Follow<TOpenAPIParameter>(LParameter));
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestFollowCircularRaises;
var
  LResolver: TOpenAPIResolver;
begin
  Load(Head + ',"components":{"parameters":{"A":{"$ref":"#/components/parameters/B"},' +
    '"B":{"$ref":"#/components/parameters/A"}}}}');
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    Assert.WillRaise(
      procedure
      begin
        LResolver.Follow<TOpenAPIParameter>(FDocument.Components.Parameters['A']);
      end, EOpenAPIException);
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestRefresh;
var
  LResolver: TOpenAPIResolver;
begin
  Load(ValidDoc);
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    FDocument.Components.AddSchema('New');
    Assert.IsNull(LResolver.Resolve('#/components/schemas/New'));
    LResolver.Refresh;
    Assert.IsNotNull(LResolver.Resolve('#/components/schemas/New'));
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestUnusedComponents;
var
  LResolver: TOpenAPIResolver;
  LUnused: TArray<string>;
begin
  Load(ValidDoc);
  FDocument.Components.AddSchema('Orphan').Type_ := 'string';
  LResolver := TOpenAPIResolver.Create(FDocument);
  try
    LUnused := LResolver.UnusedComponents;
    // "key" is named by the security requirement; Pet, Id and Error are referenced
    Assert.AreEqual(2, Length(LUnused), string.Join(', ', LUnused));
    Assert.AreEqual('#/components/schemas/Orphan', LUnused[0]);
    Assert.AreEqual('#/components/securitySchemes/oauth', LUnused[1]);
  finally
    LResolver.Free;
  end;
end;

procedure TTestOpenAPIWalkerResolver.TestFind;
begin
  Load(ValidDoc);
  Assert.AreSame(FDocument.Components.Responses['Error'],
    TOpenAPIResolver.Find<TOpenAPIResponse>(FDocument, '#/components/responses/Error'));
end;

{ TTestOpenAPIValidator }

function TTestOpenAPIValidator.Issues(const AJSON: string): TArray<TOpenAPIIssue>;
var
  LDocument: TOpenAPIDocument;
begin
  LDocument := TOpenAPIIO.FromJSON(AJSON);
  try
    Result := TOpenAPIValidator.Validate(LDocument);
  finally
    LDocument.Free;
  end;
end;

function TTestOpenAPIValidator.Describe(const AIssues: TArray<TOpenAPIIssue>): string;
var
  LIssue: TOpenAPIIssue;
begin
  Result := '';
  for LIssue in AIssues do
    Result := Result + sLineBreak + LIssue.ToString;
end;

procedure TTestOpenAPIValidator.AssertIssue(const AIssues: TArray<TOpenAPIIssue>; ASeverity: TOpenAPIIssueSeverity;
  const APath, AText: string);
var
  LIssue: TOpenAPIIssue;
begin
  for LIssue in AIssues do
    if (LIssue.Severity = ASeverity) and (LIssue.Path = APath) and LIssue.Message.Contains(AText) then
      Exit;
  Assert.Fail(Format('No issue at %s with "%s". Issues:%s', [APath, AText, Describe(AIssues)]));
end;

procedure TTestOpenAPIValidator.TestValidDocument;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(ValidDoc);
  Assert.AreEqual(0, Length(LIssues), Describe(LIssues));
end;

procedure TTestOpenAPIValidator.TestSamplesHaveNoErrors;
var
  LFile: string;
  LDocument: TOpenAPIDocument;
  LIssues: TArray<TOpenAPIIssue>;
  LIssue: TOpenAPIIssue;
  LErrors: string;
begin
  // No false errors on real documents
  Assert.IsNotEmpty(SamplesDir, 'Demos\Data\samples not found');
  LErrors := '';
  for LFile in TDirectory.GetFiles(SamplesDir, '*.json') do
  begin
    LDocument := TOpenAPIIO.FromFile(LFile);
    try
      LIssues := TOpenAPIValidator.Validate(LDocument);
    finally
      LDocument.Free;
    end;
    for LIssue in LIssues do
      if LIssue.Severity = TOpenAPIIssueSeverity.Error then
        LErrors := LErrors + sLineBreak + TPath.GetFileName(LFile) + ': ' + LIssue.ToString;
  end;
  Assert.AreEqual('', LErrors);
end;

procedure TTestOpenAPIValidator.TestRequiredInfo;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues('{"openapi":"3.1.0","info":{},"paths":{}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/info', 'no title');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/info', 'no version');
end;

procedure TTestOpenAPIValidator.TestEmptyDocument;
begin
  AssertIssue(Issues(Head + '}'), TOpenAPIIssueSeverity.Error, '#', 'at least one of paths');
end;

procedure TTestOpenAPIValidator.TestPathMustStartWithSlash;
begin
  AssertIssue(Issues(Head + ',"paths":{"pets":{"get":{' + Ok + '}}}}'), TOpenAPIIssueSeverity.Error, '#/paths/pets',
    'doesn''t start with "/"');
end;

procedure TTestOpenAPIValidator.TestEquivalentPaths;
const
  Param = '{"name":"%s","in":"path","required":true,"schema":{}}';
begin
  AssertIssue(Issues(Head + ',"paths":{' +
    '"/pets/{id}":{"get":{"parameters":[' + Format(Param, ['id']) + '],' + Ok + '}},' +
    '"/pets/{name}":{"get":{"parameters":[' + Format(Param, ['name']) + '],' + Ok + '}}}}'),
    TOpenAPIIssueSeverity.Error, '#/paths/~1pets~1{name}', 'is the same as "/pets/{id}"');
end;

procedure TTestOpenAPIValidator.TestPathParameterNotDeclared;
begin
  AssertIssue(Issues(Head + ',"paths":{"/pets/{id}":{"get":{' + Ok + '}}}}'), TOpenAPIIssueSeverity.Error,
    '#/paths/~1pets~1{id}/get', 'path parameter "id" is not declared');
end;

procedure TTestOpenAPIValidator.TestPathParameterNotInPath;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(Head + ',"paths":{"/pets":{"get":{"parameters":[{"name":"id","in":"path","schema":{}}],' +
    Ok + '}}}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1pets/get', 'path parameter "id" is not in the path');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1pets/get/parameters/0', 'must be required');
end;

procedure TTestOpenAPIValidator.TestDuplicateOperationId;
begin
  AssertIssue(Issues(Head + ',"paths":{"/a":{"get":{"operationId":"x",' + Ok + '}},' +
    '"/b":{"get":{"operationId":"x",' + Ok + '}}}}'), TOpenAPIIssueSeverity.Error, '#/paths/~1b/get',
    'also used at #/paths/~1a/get');
end;

procedure TTestOpenAPIValidator.TestDuplicateParameter;
begin
  AssertIssue(Issues(Head + ',"paths":{"/a":{"get":{"parameters":[' +
    '{"name":"q","in":"query","schema":{}},{"$ref":"#/components/parameters/Q"}],' + Ok + '}}},' +
    '"components":{"parameters":{"Q":{"name":"q","in":"query","schema":{}}}}}'),
    TOpenAPIIssueSeverity.Error, '#/paths/~1a/get/parameters/1', 'listed twice');
end;

procedure TTestOpenAPIValidator.TestParameterSchemaAndContent;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(Head + ',"paths":{"/a":{"get":{"parameters":[' +
    '{"name":"both","in":"query","schema":{},"content":{"application/json":{}}},' +
    '{"name":"none","in":"query"}],' + Ok + '}}}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1a/get/parameters/0', 'both a schema and content');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1a/get/parameters/1', 'neither a schema nor content');
end;

procedure TTestOpenAPIValidator.TestResponseRules;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(Head + ',"paths":{"/a":{"get":{"responses":{"200":{},"20X":{"description":"x"}}}}}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1a/get/responses/200', 'no description');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/paths/~1a/get/responses/20X', 'Invalid response code');
end;

procedure TTestOpenAPIValidator.TestReferenceNotFound;
begin
  AssertIssue(Issues(Head + ',"components":{"schemas":{"A":{"properties":{"b":{"$ref":"#/components/schemas/B"}}}}}}'),
    TOpenAPIIssueSeverity.Error, '#/components/schemas/A/properties/b', 'Reference not found');
end;

procedure TTestOpenAPIValidator.TestReferenceWrongKind;
begin
  AssertIssue(Issues(Head + ',"paths":{"/a":{"get":{"parameters":[{"$ref":"#/components/schemas/S"}],' + Ok +
    '}}},"components":{"schemas":{"S":{"type":"string"}}}}'), TOpenAPIIssueSeverity.Error,
    '#/paths/~1a/get/parameters/0', 'points to a Schema, not a Parameter');
end;

procedure TTestOpenAPIValidator.TestCircularReference;
begin
  AssertIssue(Issues(Head + ',"components":{"parameters":{"A":{"$ref":"#/components/parameters/B"},' +
    '"B":{"$ref":"#/components/parameters/A"}}}}'), TOpenAPIIssueSeverity.Error, '#/components/parameters/A',
    'Circular reference');
end;

procedure TTestOpenAPIValidator.TestUncheckedReferencesAreWarnings;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(Head + ',"components":{"schemas":{' +
    '"A":{"$ref":"common.json#/Pet"},"B":{"$defs":{"N":{"type":"string"}},"$ref":"#/$defs/N"}}}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Warning, '#/components/schemas/A', 'External reference not checked');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Warning, '#/components/schemas/B', 'Reference not checked');
  Assert.IsFalse(TOpenAPIValidator.HasErrors(LIssues), Describe(LIssues));
end;

procedure TTestOpenAPIValidator.TestSecurityRules;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues(Head + ',"security":[{"missing":[]}],"components":{"securitySchemes":{' +
    '"key":{"type":"apiKey","in":"header"},"oauth":{"type":"oauth2","flows":{}},' +
    '"code":{"type":"oauth2","flows":{"authorizationCode":{"tokenUrl":"https://t","scopes":{}}}}}}}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/security/0', 'scheme "missing" is not in the components');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/components/securitySchemes/key', 'has no name');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/components/securitySchemes/oauth', 'has no flows');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/components/securitySchemes/code/flows/authorizationCode',
    'no authorizationUrl');
end;

procedure TTestOpenAPIValidator.TestComponentName;
begin
  AssertIssue(Issues(Head + ',"components":{"schemas":{"My Pet":{"type":"string"}}}}'), TOpenAPIIssueSeverity.Error,
    '#/components/schemas/My Pet', 'Invalid component name');
end;

procedure TTestOpenAPIValidator.TestDiscriminatorWithoutPropertyName;
begin
  AssertIssue(Issues(Head + ',"components":{"schemas":{"P":{"discriminator":{"mapping":{"a":"#/x"}}}}}}'),
    TOpenAPIIssueSeverity.Error, '#/components/schemas/P/discriminator', 'no propertyName');
end;

procedure TTestOpenAPIValidator.TestLicenseAndTags;
var
  LIssues: TArray<TOpenAPIIssue>;
begin
  LIssues := Issues('{"openapi":"3.1.0","info":{"title":"t","version":"1","license":{"name":"MIT",' +
    '"identifier":"MIT","url":"https://mit"}},"paths":{},"tags":[{"name":"a"},{"name":"a"}]}');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/info/license', 'both an identifier and a url');
  AssertIssue(LIssues, TOpenAPIIssueSeverity.Error, '#/tags/1', 'listed twice');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIWalkerResolver);
  TDUnitX.RegisterTestFixture(TTestOpenAPIValidator);

end.
