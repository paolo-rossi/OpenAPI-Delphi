{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Core.Resolver;

interface

uses
  System.SysUtils, System.Generics.Collections,

  OpenAPI.Core.Walker,
  OpenAPI.Model.Base,
  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   Resolves local "$ref" values ("#/components/schemas/Pet", "#/paths/~1pets/get/responses/200"...) to the model
  ///   objects of a document. It indexes the document when created: call Refresh after changing the document.
  ///   External references ("pets.json#/Pet") aren't resolved
  /// </summary>
  TOpenAPIResolver = class
  private
    FDocument: TOpenAPIDocument;
    FIndex: TDictionary<string, TObject>;
    FPaths: TDictionary<TObject, string>;
    FOrder: TList<string>;
    class function PercentDecode(const AText: string): string; static;
  public
    constructor Create(ADocument: TOpenAPIDocument);
    destructor Destroy; override;

    /// <summary>
    ///   Indexes the document again, after it changed
    /// </summary>
    procedure Refresh;

    /// <summary>
    ///   A local reference in the form the index uses: percent-encoding decoded ("%7B" is "{"). Empty for a reference
    ///   that isn't local (doesn't start with "#")
    /// </summary>
    class function NormalizeReference(const ARef: string): string; static;

    /// <summary>
    ///   The object a local reference points to, or nil when it points to nothing in the model (or isn't local)
    /// </summary>
    function Resolve(const ARef: string): TObject; overload;

    /// <summary>
    ///   As Resolve, nil also when the object isn't a T
    /// </summary>
    function Resolve<T: class>(const ARef: string): T; overload;

    /// <summary>
    ///   Follows the "$ref" of AModel, and of what it points to, up to an object that isn't a reference. AModel itself
    ///   when it isn't a reference; nil when a reference doesn't resolve to a T. Raises EOpenAPIException on a circular
    ///   chain of references
    /// </summary>
    function Follow<T: TOpenAPIModelReference>(AModel: T): T;

    /// <summary>
    ///   The location of an object of the document ("#/components/schemas/Pet"), empty if it isn't in it
    /// </summary>
    function PathOf(AObject: TObject): string;

    /// <summary>
    ///   Calls AVisitor for every object of the document, in document order, from the index (no new walk)
    /// </summary>
    procedure ForEachObject(const AVisitor: TOpenAPIVisitor);

    /// <summary>
    ///   The components no "$ref" points to (and the security schemes no security requirement names), as paths in
    ///   document order. A component counts as used when anything refers to it, even another unused component
    /// </summary>
    function UnusedComponents: TArray<string>;

    /// <summary>
    ///   Resolves one reference: creates a resolver for ADocument, resolves ARef and frees it. For many references,
    ///   create a resolver once
    /// </summary>
    class function Find<T: class>(ADocument: TOpenAPIDocument; const ARef: string): T; static;

    property Document: TOpenAPIDocument read FDocument;
  end;

implementation

uses
  System.TypInfo,

  OpenAPI.Core.Exceptions,
  OpenAPI.Model.Reference;

const
  ComponentsToken = 'components';
  SecuritySchemesPath = '#/components/securitySchemes/';

/// <summary>
///   The component a path is in ("#/components/schemas/Pet" for "#/components/schemas/Pet/properties/name"), empty
///   if it isn't in one
/// </summary>
function ComponentOf(const APath: string): string;
var
  LTokens: TArray<string>;
begin
  LTokens := APath.Split(['/']);
  if (Length(LTokens) >= 4) and (LTokens[0] = '#') and (LTokens[1] = ComponentsToken) then
    Result := string.Join('/', LTokens, 0, 4)
  else
    Result := '';
end;

{ TOpenAPIResolver }

constructor TOpenAPIResolver.Create(ADocument: TOpenAPIDocument);
begin
  inherited Create;
  FDocument := ADocument;
  FIndex := TDictionary<string, TObject>.Create;
  FPaths := TDictionary<TObject, string>.Create;
  FOrder := TList<string>.Create;
  Refresh;
end;

destructor TOpenAPIResolver.Destroy;
begin
  FOrder.Free;
  FPaths.Free;
  FIndex.Free;
  inherited;
end;

procedure TOpenAPIResolver.Refresh;
begin
  FIndex.Clear;
  FPaths.Clear;
  FOrder.Clear;

  TOpenAPIWalker.Run(FDocument,
    procedure(const APath: string; AObject: TObject)
    begin
      FIndex.AddOrSetValue(APath, AObject);
      FPaths.AddOrSetValue(AObject, APath);
      FOrder.Add(APath);
    end);
end;

class function TOpenAPIResolver.PercentDecode(const AText: string): string;
var
  LBytes: TBytes;
  LCount: Integer;
  LIndex: Integer;
  LCharBytes: TBytes;
  LHex: Integer;
begin
  if not AText.Contains('%') then
    Exit(AText);

  // Percent-encoding encodes UTF-8 bytes: decode to bytes, then to text
  SetLength(LBytes, Length(AText) * 4);
  LCount := 0;
  LIndex := 1;
  while LIndex <= Length(AText) do
  begin
    if (AText[LIndex] = '%') and (LIndex + 2 <= Length(AText)) and
      TryStrToInt('$' + Copy(AText, LIndex + 1, 2), LHex) then
    begin
      LBytes[LCount] := Byte(LHex);
      Inc(LCount);
      Inc(LIndex, 3);
    end
    else
    begin
      LCharBytes := TEncoding.UTF8.GetBytes(string(AText[LIndex]));
      Move(LCharBytes[0], LBytes[LCount], Length(LCharBytes));
      Inc(LCount, Length(LCharBytes));
      Inc(LIndex);
    end;
  end;
  Result := TEncoding.UTF8.GetString(LBytes, 0, LCount);
end;

class function TOpenAPIResolver.NormalizeReference(const ARef: string): string;
begin
  if not ARef.StartsWith('#') then
    Exit('');
  Result := PercentDecode(ARef);
end;

function TOpenAPIResolver.Resolve(const ARef: string): TObject;
var
  LKey: string;
begin
  LKey := NormalizeReference(ARef);
  if (LKey = '') or not FIndex.TryGetValue(LKey, Result) then
    Result := nil;
end;

function TOpenAPIResolver.Resolve<T>(const ARef: string): T;
var
  LObject: TObject;
begin
  LObject := Resolve(ARef);
  if Assigned(LObject) and LObject.InheritsFrom(GetTypeData(TypeInfo(T))^.ClassType) then
    Result := T(LObject)
  else
    Result := nil;
end;

function TOpenAPIResolver.Follow<T>(AModel: T): T;
var
  LSeen: TList<TObject>;
  LTarget: TObject;
begin
  Result := AModel;
  if not Assigned(Result) or not Result.IsReference then
    Exit;

  LSeen := TList<TObject>.Create;
  try
    while Assigned(Result) and Result.IsReference do
    begin
      if LSeen.Contains(Result) then
        raise EOpenAPIException.CreateFmt('Circular reference: %s', [Result.Reference.GetFullReference]);
      LSeen.Add(Result);

      LTarget := Resolve(Result.Reference.GetFullReference);
      if not Assigned(LTarget) or not LTarget.InheritsFrom(GetTypeData(TypeInfo(T))^.ClassType) then
        Exit(nil);
      Result := T(LTarget);
    end;
  finally
    LSeen.Free;
  end;
end;

function TOpenAPIResolver.PathOf(AObject: TObject): string;
begin
  if not FPaths.TryGetValue(AObject, Result) then
    Result := '';
end;

procedure TOpenAPIResolver.ForEachObject(const AVisitor: TOpenAPIVisitor);
var
  LPath: string;
begin
  for LPath in FOrder do
    AVisitor(LPath, FIndex[LPath]);
end;

function TOpenAPIResolver.UnusedComponents: TArray<string>;
var
  LUsed: TDictionary<string, Boolean>;
  LPath: string;
  LObject: TObject;
  LModel: TOpenAPIModelReference;
  LKey: string;
  LTokens: TArray<string>;
begin
  Result := [];
  LUsed := TDictionary<string, Boolean>.Create;
  try
    for LPath in FOrder do
    begin
      LObject := FIndex[LPath];
      if LObject is TOpenAPIModelReference then
      begin
        LModel := TOpenAPIModelReference(LObject);
        if LModel.IsReference then
        begin
          LKey := ComponentOf(NormalizeReference(LModel.Reference.GetFullReference));
          if LKey <> '' then
            LUsed.AddOrSetValue(LKey, True);
        end;
      end
      else if LObject is TOpenAPISecurityRequirement then
        for LKey in TOpenAPISecurityRequirement(LObject).Keys do
          LUsed.AddOrSetValue(SecuritySchemesPath + TOpenAPIWalker.EscapeToken(LKey), True);
    end;

    for LPath in FOrder do
    begin
      LTokens := LPath.Split(['/']);
      if (Length(LTokens) = 4) and (LTokens[1] = ComponentsToken) and not LUsed.ContainsKey(LPath) then
        Result := Result + [LPath];
    end;
  finally
    LUsed.Free;
  end;
end;

class function TOpenAPIResolver.Find<T>(ADocument: TOpenAPIDocument; const ARef: string): T;
var
  LResolver: TOpenAPIResolver;
begin
  LResolver := TOpenAPIResolver.Create(ADocument);
  try
    Result := LResolver.Resolve<T>(ARef);
  finally
    LResolver.Free;
  end;
end;

end.
