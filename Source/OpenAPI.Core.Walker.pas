{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Core.Walker;

interface

uses
  System.SysUtils, System.Rtti, System.Generics.Collections;

type
  /// <summary>
  ///   Called for each object of the document, with its location as a JSON Pointer in URI fragment form
  ///   ("#/paths/~1pets/get"), the same form a "$ref" uses
  /// </summary>
  TOpenAPIVisitor = reference to procedure(const APath: string; AObject: TObject);

  /// <summary>
  ///   Walks an OpenAPI model, parents before children, in document order. It finds the members through RTTI, with
  ///   the JSON names they're written with ([NeonProperty], otherwise camelCase), so a member added to the model is
  ///   walked without changing this class. Visits the model objects, their lists and maps, and the other objects
  ///   they hold (TOpenAPIAny, security requirements...). Doesn't go into extensions, "$ref" objects
  ///   (TOpenAPIReference) or raw JSON (TJSONValue)
  /// </summary>
  TOpenAPIWalker = class
  private type
    TMember = record
      Prop: TRttiProperty;
      Name: string;
    end;
  private
    FContext: TRttiContext;
    FMembers: TDictionary<TClass, TArray<TMember>>;
    FVisitor: TOpenAPIVisitor;
    function MembersOf(AClass: TClass): TArray<TMember>;
    procedure WalkObject(AObject: TObject; const APath: string);
  public
    constructor Create(const AVisitor: TOpenAPIVisitor);
    destructor Destroy; override;

    /// <summary>
    ///   Visits ARoot and everything under it. ARootPath is ARoot's own path: "#" for a document
    /// </summary>
    procedure Walk(ARoot: TObject; const ARootPath: string = '#');

    /// <summary>
    ///   Creates a walker, walks ARoot and frees the walker
    /// </summary>
    class procedure Run(ARoot: TObject; const AVisitor: TOpenAPIVisitor; const ARootPath: string = '#'); static;

    /// <summary>
    ///   A key as a JSON Pointer token: "~" is written "~0", "/" is written "~1"
    /// </summary>
    class function EscapeToken(const AToken: string): string; static;

    /// <summary>
    ///   The reverse of EscapeToken
    /// </summary>
    class function UnescapeToken(const AToken: string): string; static;
  end;

implementation

uses
  System.TypInfo, System.JSON,

  Neon.Core.Attributes,
  Neon.Core.Persistence,

  OpenAPI.Model.Base,
  OpenAPI.Model.Reference,
  OpenAPI.Model.Classes;

{ TOpenAPIWalker }

constructor TOpenAPIWalker.Create(const AVisitor: TOpenAPIVisitor);
begin
  inherited Create;
  FContext := TRttiContext.Create;
  FMembers := TDictionary<TClass, TArray<TMember>>.Create;
  FVisitor := AVisitor;
end;

destructor TOpenAPIWalker.Destroy;
begin
  FMembers.Free;
  FContext.Free;
  inherited;
end;

class function TOpenAPIWalker.EscapeToken(const AToken: string): string;
begin
  Result := AToken.Replace('~', '~0').Replace('/', '~1');
end;

class function TOpenAPIWalker.UnescapeToken(const AToken: string): string;
begin
  Result := AToken.Replace('~1', '/').Replace('~0', '~');
end;

function TOpenAPIWalker.MembersOf(AClass: TClass): TArray<TMember>;
var
  LProp: TRttiProperty;
  LAttr: TCustomAttribute;
  LMember: TMember;
  LSkip: Boolean;
  LClass: TClass;
begin
  if FMembers.TryGetValue(AClass, Result) then
    Exit;

  Result := [];
  for LProp in FContext.GetType(AClass).GetProperties do
  begin
    if (LProp.Visibility < mvPublic) or not LProp.IsReadable or not LProp.PropertyType.IsInstance then
      Continue;

    // Not walked: the "$ref" (part of its owner), extensions and raw JSON (no model objects inside)
    LClass := LProp.PropertyType.AsInstance.MetaclassType;
    if LClass.InheritsFrom(TOpenAPIReference) or LClass.InheritsFrom(TOpenAPIExtensions) or
      LClass.InheritsFrom(TJSONValue) then
      Continue;

    LSkip := False;
    LMember.Prop := LProp;
    LMember.Name := TCaseAlgorithm.PascalToCamel(LProp.Name);
    for LAttr in LProp.GetAttributes do
      if (LAttr is NeonIgnoreAttribute) or (LAttr is NeonUnwrappedAttribute) then
        LSkip := True
      else if LAttr is NeonPropertyAttribute then
        LMember.Name := NeonPropertyAttribute(LAttr).Value;

    if not LSkip then
      Result := Result + [LMember];
  end;

  FMembers.Add(AClass, Result);
end;

procedure TOpenAPIWalker.WalkObject(AObject: TObject; const APath: string);
var
  LContainer: IOpenAPIContainer;
  LMember: TMember;
  LValue: TValue;
begin
  FVisitor(APath, AObject);

  if Supports(AObject, IOpenAPIContainer, LContainer) then
  begin
    LContainer.EnumerateItems(
      procedure(const AKey: string; AItem: TObject)
      begin
        WalkObject(AItem, APath + '/' + EscapeToken(AKey));
      end);
    Exit;
  end;

  // Only the model classes have members worth walking (not dictionaries, TOpenAPIAny...)
  if not (AObject is TOpenAPIModel) then
    Exit;

  for LMember in MembersOf(AObject.ClassType) do
  begin
    LValue := LMember.Prop.GetValue(AObject);
    if LValue.IsObject and (LValue.AsObject <> nil) then
      WalkObject(LValue.AsObject, APath + '/' + EscapeToken(LMember.Name));
  end;

  // A callback's path items are written directly in the callback, keyed by their expression
  if AObject is TOpenAPICallback then
    TOpenAPICallback(AObject).PathItems.EnumerateItems(
      procedure(const AKey: string; AItem: TObject)
      begin
        WalkObject(AItem, APath + '/' + EscapeToken(AKey));
      end);
end;

procedure TOpenAPIWalker.Walk(ARoot: TObject; const ARootPath: string);
begin
  if Assigned(ARoot) then
    WalkObject(ARoot, ARootPath);
end;

class procedure TOpenAPIWalker.Run(ARoot: TObject; const AVisitor: TOpenAPIVisitor; const ARootPath: string);
var
  LWalker: TOpenAPIWalker;
begin
  LWalker := TOpenAPIWalker.Create(AVisitor);
  try
    LWalker.Walk(ARoot, ARootPath);
  finally
    LWalker.Free;
  end;
end;

end.
