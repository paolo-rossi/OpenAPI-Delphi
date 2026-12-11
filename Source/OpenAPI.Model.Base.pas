{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Model.Base;

interface

uses
  System.SysUtils, System.Classes, System.Rtti, System.Generics.Collections,
  System.JSON,

  Neon.Core.Types,
  Neon.Core.Nullables,
  Neon.Core.Attributes,
  OpenAPI.Core.Exceptions,
  OpenAPI.Model.Reference;

{$IF RTLVersion < 36}
  {$MESSAGE FATAL 'OpenAPI-Delphi needs Delphi 12 Athens or later (TOrderedDictionary keeps the document order)'}
{$ENDIF}

type
  /// <summary>
  ///   Called for each item of a container: AKey is the map key, or the index in a list
  /// </summary>
  TOpenAPIItemProc = reference to procedure(const AKey: string; AItem: TObject);

  /// <summary>
  ///   A list or map of model objects, seen without its generic type (used by the document walker). Not reference
  ///   counted: the container is owned by its parent, as always
  /// </summary>
  IOpenAPIContainer = interface
  ['{6F0E5A57-3C2B-4D8E-9B71-2A4C8D1E5F30}']
    /// <summary>
    ///   Calls AProc for each item that is an object, in order
    /// </summary>
    procedure EnumerateItems(const AProc: TOpenAPIItemProc);
  end;

  /// <summary>
  /// Base class for OpenAPI model classes
  /// </summary>
  TOpenAPIModel = class
  protected
    FSubObjects: TObjectList<TObject>;
  public
    constructor Create;
    destructor Destroy; override;
    function CreateSubObject<T: class, constructor>: T;
    function AddSubObject<T: class>(Value: T): T;
    function RemoveSubObject<T: class>(const Value: T): Integer;
  end;

  /// <summary>
  ///   Class for <c>OpenAPI Extensions</c>. Extensions are custom properties
  ///   and they can be used to describe extra functionality that is not
  ///   covered by the standard <c>OpenAPI</c> Specification.
  /// </summary>
  TOpenAPIExtensions = class(TOpenAPIModel)
  private
    FValues: TJSONObject;
    procedure CheckName(const AName: string);
  public
    constructor Create;

    procedure Add(const AName: string; const AValue: NullString); overload;
    procedure Add(const AName: string; const AValue: NullDouble); overload;
    procedure Add(const AName: string; const AValue: NullInteger); overload;
    procedure Add(const AName: string; const AValue: NullBoolean); overload;
    procedure Add(const AName: string; const AValue: TJSONValue; AOWned: Boolean = True); overload;
  public
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Values: TJSONObject read FValues write FValues;
  end;

  /// <summary>
  ///   Class for a property extension
  /// </summary>
  /// <remarks>
  ///   Deprecated, use TOpenAPIExtensions
  /// </remarks>
  TOpenAPIExtension = class(TObjectDictionary<string, TValue>)
  public
    constructor Create;
  end;

  /// <summary>
  ///   Base class for OpenAPI classes that are Extensible ( <c>OpenAPIInfo,
  ///   OpenAPIPaths, OpenAPIPathItem, OpenAPIOperation, OpenAPIParameter,
  ///   OpenAPIResponses, OpenAPITag, OpenAPISecurityScheme</c>)
  /// </summary>
  TOpenAPIExtensible = class(TOpenAPIModel)
  protected
    FExtensions: TOpenAPIExtensions;
  public
    constructor Create;

    /// <summary>
    /// This object MAY be extended with Specification Extensions.
    /// </summary>
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Extensions: TOpenAPIExtensions read FExtensions write FExtensions;
  end;

  /// <summary>
  ///   Class for the <c>Reference Object</c>
  /// </summary>
  TOpenAPIModelReference = class(TOpenAPIExtensible)
  protected
    FReference: TOpenAPIReference;
  public
    constructor Create;

    function IsReference: Boolean;

    /// <summary>
    /// Reference object.
    /// </summary>
    [NeonProperty('$ref')][NeonInclude(IncludeIf.NotEmpty)]
    property Reference: TOpenAPIReference read FReference write FReference;
  end;


  /// <summary>
  ///   Base class for the value-based lists
  /// </summary>
  TOpenAPIList<T> = class(TList<T>)
  public
    function IsEmpty: Boolean;
  end;

  /// <summary>
  ///   Base class for the OpenAPI lists
  /// </summary>
  TOpenAPIModelList<T: class> = class(TObjectList<T>, IOpenAPIContainer)
  protected
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  public
    constructor Create;
    function IsEmpty: Boolean;

    /// <summary>
    ///   IOpenAPIContainer: the items, keyed by their index
    /// </summary>
    procedure EnumerateItems(const AProc: TOpenAPIItemProc);
  end;

  /// <summary>
  ///   Map that keeps the insertion order, so a document is written with its keys in the order they were read or
  ///   added. Doesn't own its values: for plain values (strings, arrays...). Still a TDictionary, so code written
  ///   against TDictionary keeps working
  /// </summary>
  TOpenAPIMap<K, V> = class(TOrderedDictionary<K, V>)
  public
    destructor Destroy; override;
  end;

  /// <summary>
  ///   Value-owned map that keeps the insertion order, so a document is written with its paths, schemas,
  ///   responses... in the order they were read or added
  /// </summary>
  TOpenAPIOwnedMap<K, V> = class(TOrderedDictionary<K, V>, IOpenAPIContainer)
  protected
    procedure ValueNotify(const Value: V; Action: TCollectionNotification); override;
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   IOpenAPIContainer: the values that are objects, keyed by their key, in insertion order
    /// </summary>
    procedure EnumerateItems(const AProc: TOpenAPIItemProc);
  end;

  /// <summary>
  ///   Base class for the OpenAPI Maps
  /// </summary>
  TOpenAPIModelMap<T> = class(TOpenAPIOwnedMap<string, T>)
  public
    function IsEmpty: Boolean;
  end;

  /// <summary>
  ///   Base class for the OpenAPI maps extensible with the Extension
  ///   Specifications
  /// </summary>
  TOpenAPIModelExtensibleMap<T> = class(TOpenAPIModelMap<T>)
  private
    FExtensions: TOpenAPIExtensions;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    /// This object MAY be extended with Specification Extensions.
    /// </summary>
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Extensions: TOpenAPIExtensions read FExtensions write FExtensions;
  end;

implementation

{ TOpenAPIModel }

function TOpenAPIModel.AddSubObject<T>(Value: T): T;
begin
  FSubObjects.Add(Value);
  Result := Value;
end;

constructor TOpenAPIModel.Create;
begin
  FSubObjects := TObjectList<TObject>.Create(True);
end;

function TOpenAPIModel.CreateSubObject<T>: T;
begin
  Result := T.Create;
  FSubObjects.Add(Result);
end;

destructor TOpenAPIModel.Destroy;
begin
  FSubObjects.Free;
  inherited;
end;

function TOpenAPIModel.RemoveSubObject<T>(const Value: T): Integer;
begin
  Result := FSubObjects.Remove(Value);
end;

{ TOpenAPIExtension }

constructor TOpenAPIExtension.Create;
begin
  inherited Create();
end;

procedure TOpenAPIExtensions.Add(const AName: string; const AValue: NullString);
begin
  CheckName(AName);
  FValues.AddPair(AName, AValue.Value);
end;

procedure TOpenAPIExtensions.Add(const AName: string; const AValue: NullDouble);
begin
  CheckName(AName);
  FValues.AddPair(AName, TJSONNumber.Create(AValue.Value));
end;

procedure TOpenAPIExtensions.Add(const AName: string; const AValue: NullInteger);
begin
  CheckName(AName);
  FValues.AddPair(AName, TJSONNumber.Create(AValue.Value));
end;

procedure TOpenAPIExtensions.Add(const AName: string; const AValue: NullBoolean);
begin
  CheckName(AName);
  FValues.AddPair(AName, TJSONBool.Create(AValue.Value));
end;

procedure TOpenAPIExtensions.CheckName(const AName: string);
begin
  if not AName.StartsWith('x-') then
    raise EOpenAPIException.Create('An extension must start with "x-"');
end;

constructor TOpenAPIExtensions.Create;
begin
  inherited Create;
  FValues := CreateSubObject<TJSONObject>;
end;

procedure TOpenAPIExtensions.Add(const AName: string; const AValue: TJSONValue; AOWned: Boolean);
begin
  CheckName(AName);
  if AOWned then
    FValues.AddPair(AName, AValue)
  else
    FValues.AddPair(AName, AValue.Clone as TJSONValue);
end;

{ TOpenAPIExtensible }

constructor TOpenAPIExtensible.Create;
begin
  inherited Create;
  FExtensions := CreateSubObject<TOpenAPIExtensions>;
end;

{ TOpenAPIModelReference }

constructor TOpenAPIModelReference.Create;
begin
  inherited Create;
  FReference := CreateSubObject<TOpenAPIReference>;
end;

function TOpenAPIModelReference.IsReference: Boolean;
begin
  Result := not FReference.IsEmpty;
end;

{ TOpenAPIModelExtensibleMap<T> }

constructor TOpenAPIModelExtensibleMap<T>.Create;
begin
  inherited Create;
  FExtensions := TOpenAPIExtensions.Create;
end;

destructor TOpenAPIModelExtensibleMap<T>.Destroy;
begin
  FExtensions.Free;
  inherited;
end;

{ TOpenAPIModelList<T> }

constructor TOpenAPIModelList<T>.Create;
begin
  inherited Create(True);
end;

function TOpenAPIModelList<T>.IsEmpty: Boolean;
begin
  Result := Count = 0;
end;

procedure TOpenAPIModelList<T>.EnumerateItems(const AProc: TOpenAPIItemProc);
var
  LIndex: Integer;
begin
  for LIndex := 0 to Count - 1 do
    if Assigned(Items[LIndex]) then
      AProc(LIndex.ToString, Items[LIndex]);
end;

function TOpenAPIModelList<T>.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TOpenAPIModelList<T>._AddRef: Integer;
begin
  Result := -1;
end;

function TOpenAPIModelList<T>._Release: Integer;
begin
  Result := -1;
end;

{ TOpenAPIMap<K, V> }

destructor TOpenAPIMap<K, V>.Destroy;
begin
  // See TOpenAPIOwnedMap.Destroy
  Clear;
  inherited;
end;

{ TOpenAPIOwnedMap<K, V> }

constructor TOpenAPIOwnedMap<K, V>.Create;
begin
  inherited Create;
end;

destructor TOpenAPIOwnedMap<K, V>.Destroy;
begin
  // TOrderedDictionary.Clear empties the key list first: without it, each key removed by the
  // inherited destructor is searched in the key list (quadratic on large maps)
  Clear;
  inherited;
end;

procedure TOpenAPIOwnedMap<K, V>.ValueNotify(const Value: V; Action: TCollectionNotification);
begin
  inherited;
  // Owns the values, like TObjectDictionary with doOwnsValues (an extracted value isn't freed)
  if Action = cnRemoved then
    PObject(@Value)^.Free;
end;

procedure TOpenAPIOwnedMap<K, V>.EnumerateItems(const AProc: TOpenAPIItemProc);
var
  LPair: TPair<K, V>;
  LValue: TValue;
begin
  for LPair in Self do
  begin
    LValue := TValue.From<V>(LPair.Value);
    if LValue.IsObject and (LValue.AsObject <> nil) then
      AProc(TValue.From<K>(LPair.Key).ToString, LValue.AsObject);
  end;
end;

function TOpenAPIOwnedMap<K, V>.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TOpenAPIOwnedMap<K, V>._AddRef: Integer;
begin
  Result := -1;
end;

function TOpenAPIOwnedMap<K, V>._Release: Integer;
begin
  Result := -1;
end;

{ TOpenAPIModelMap<T> }

function TOpenAPIModelMap<T>.IsEmpty: Boolean;
begin
  Result := Count = 0;
end;

{ TOpenAPIList<T> }

function TOpenAPIList<T>.IsEmpty: Boolean;
begin
  Result := Count = 0;
end;

end.
