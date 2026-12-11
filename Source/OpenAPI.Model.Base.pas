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

    /// <summary>
    ///   The setter of every object property: the model owns the objects reachable through its properties. Stores
    ///   AValue in AField and takes ownership of it, freeing the object AField held before. Assigning the object
    ///   already there does nothing (Neon assigns back the instance it has just read into)
    /// </summary>
    /// <remarks>
    ///   AValue is handed over: don't free it, don't assign it to a second parent, and don't assign an object owned
    ///   by the one it replaces (Schema.Items := Schema.Items.Items frees the new value with the old one)
    /// </remarks>
    procedure SetOwned<T: class>(var AField: T; const AValue: T);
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
    procedure SetValues(const AValue: TJSONObject);
  public
    constructor Create;

    procedure Add(const AName: string; const AValue: NullString); overload;
    procedure Add(const AName: string; const AValue: NullDouble); overload;
    procedure Add(const AName: string; const AValue: NullInteger); overload;
    procedure Add(const AName: string; const AValue: NullBoolean); overload;
    procedure Add(const AName: string; const AValue: TJSONValue; AOWned: Boolean = True); overload;
  public
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Values: TJSONObject read FValues write SetValues;
  end;

  /// <summary>
  ///   Base class for OpenAPI classes that are Extensible ( <c>OpenAPIInfo,
  ///   OpenAPIPaths, OpenAPIPathItem, OpenAPIOperation, OpenAPIParameter,
  ///   OpenAPIResponses, OpenAPITag, OpenAPISecurityScheme</c>)
  /// </summary>
  TOpenAPIExtensible = class(TOpenAPIModel)
  protected
    FExtensions: TOpenAPIExtensions;
  private
    procedure SetExtensions(const AValue: TOpenAPIExtensions);
  public
    constructor Create;

    /// <summary>
    /// This object MAY be extended with Specification Extensions.
    /// </summary>
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Extensions: TOpenAPIExtensions read FExtensions write SetExtensions;
  end;

  /// <summary>
  ///   Class for the <c>Reference Object</c>
  /// </summary>
  TOpenAPIModelReference = class(TOpenAPIExtensible)
  protected
    FReference: TOpenAPIReference;
  private
    procedure SetReference(const AValue: TOpenAPIReference);
  public
    constructor Create;

    function IsReference: Boolean;

    /// <summary>
    /// Reference object.
    /// </summary>
    [NeonProperty('$ref')][NeonInclude(IncludeIf.NotEmpty)]
    property Reference: TOpenAPIReference read FReference write SetReference;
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
  ///   Dictionary that keeps the insertion order: for-in, Keys, Values and ToArray list the pairs in the order they
  ///   were added (setting the value of an existing key keeps its place). Works on every Delphi version, unlike the
  ///   RTL TOrderedDictionary (Delphi 12). It is a TDictionary, but code that sees it as a TDictionary enumerates it
  ///   in hash order
  /// </summary>
  TOpenAPIOrderedDictionary<K, V> = class(TDictionary<K, V>)
  public type
    TOrderedPairEnumerator = class(TEnumerator<TPair<K, V>>)
    private
      FMap: TOpenAPIOrderedDictionary<K, V>;
      FIndex: Integer;
      function GetCurrent: TPair<K, V>;
    protected
      function DoGetCurrent: TPair<K, V>; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(AMap: TOpenAPIOrderedDictionary<K, V>);
      function MoveNext: Boolean; reintroduce;
      property Current: TPair<K, V> read GetCurrent;
    end;

    TOrderedKeyEnumerator = class(TEnumerator<K>)
    private
      FMap: TOpenAPIOrderedDictionary<K, V>;
      FIndex: Integer;
      function GetCurrent: K;
    protected
      function DoGetCurrent: K; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(AMap: TOpenAPIOrderedDictionary<K, V>);
      function MoveNext: Boolean; reintroduce;
      property Current: K read GetCurrent;
    end;

    TOrderedValueEnumerator = class(TEnumerator<V>)
    private
      FMap: TOpenAPIOrderedDictionary<K, V>;
      FIndex: Integer;
      function GetCurrent: V;
    protected
      function DoGetCurrent: V; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(AMap: TOpenAPIOrderedDictionary<K, V>);
      function MoveNext: Boolean; reintroduce;
      property Current: V read GetCurrent;
    end;

    TOrderedKeyCollection = class(TEnumerable<K>)
    private
      FMap: TOpenAPIOrderedDictionary<K, V>;
      function GetCount: Integer;
    protected
      function DoGetEnumerator: TEnumerator<K>; override;
    public
      constructor Create(AMap: TOpenAPIOrderedDictionary<K, V>);
      function GetEnumerator: TOrderedKeyEnumerator; reintroduce;
      function ToArray: TArray<K>; override;
      property Count: Integer read GetCount;
    end;

    TOrderedValueCollection = class(TEnumerable<V>)
    private
      FMap: TOpenAPIOrderedDictionary<K, V>;
      function GetCount: Integer;
    protected
      function DoGetEnumerator: TEnumerator<V>; override;
    public
      constructor Create(AMap: TOpenAPIOrderedDictionary<K, V>);
      function GetEnumerator: TOrderedValueEnumerator; reintroduce;
      function ToArray: TArray<V>; override;
      property Count: Integer read GetCount;
    end;
  private
    FOrder: TList<K>;
    FKeyCollection: TOrderedKeyCollection;
    FValueCollection: TOrderedValueCollection;
    function GetOrder: TList<K>;
    function GetOrderedKeys: TOrderedKeyCollection;
    function GetOrderedValues: TOrderedValueCollection;
    function GetPair(AIndex: Integer): TPair<K, V>;
  protected
    procedure KeyNotify(const Key: K; Action: TCollectionNotification); override;
    function DoGetEnumerator: TEnumerator<TPair<K, V>>; override;
  public
    destructor Destroy; override;

    function GetEnumerator: TOrderedPairEnumerator; reintroduce;
    function ToArray: TArray<TPair<K, V>>; reintroduce;

    /// <summary>
    ///   The keys, in insertion order
    /// </summary>
    property Keys: TOrderedKeyCollection read GetOrderedKeys;

    /// <summary>
    ///   The values, in the order of their keys
    /// </summary>
    property Values: TOrderedValueCollection read GetOrderedValues;
  end;

  /// <summary>
  ///   Map that keeps the insertion order, so a document is written with its keys in the order they were read or
  ///   added. Doesn't own its values: for plain values (strings, arrays...)
  /// </summary>
  TOpenAPIMap<K, V> = class(TOpenAPIOrderedDictionary<K, V>)
  end;

  /// <summary>
  ///   Value-owned map that keeps the insertion order, so a document is written with its paths, schemas,
  ///   responses... in the order they were read or added
  /// </summary>
  TOpenAPIOwnedMap<K, V> = class(TOpenAPIOrderedDictionary<K, V>, IOpenAPIContainer)
  protected
    procedure ValueNotify(const Value: V; Action: TCollectionNotification); override;
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  public
    constructor Create;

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
    procedure SetExtensions(const AValue: TOpenAPIExtensions);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    /// This object MAY be extended with Specification Extensions.
    /// </summary>
    [NeonUnwrapped] [NeonInclude(IncludeIf.NotEmpty)]
    property Extensions: TOpenAPIExtensions read FExtensions write SetExtensions;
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

procedure TOpenAPIModel.SetOwned<T>(var AField: T; const AValue: T);
begin
  if TObject(AField) = TObject(AValue) then
    Exit;

  // FSubObjects owns its items: removing the old object frees it
  if Assigned(AField) then
    FSubObjects.Remove(AField);

  AField := AValue;
  if Assigned(AValue) then
    FSubObjects.Add(AValue);
end;

function TOpenAPIModel.RemoveSubObject<T>(const Value: T): Integer;
begin
  Result := FSubObjects.Remove(Value);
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

procedure TOpenAPIExtensible.SetExtensions(const AValue: TOpenAPIExtensions);
begin
  SetOwned<TOpenAPIExtensions>(FExtensions, AValue);
end;

constructor TOpenAPIExtensible.Create;
begin
  inherited Create;
  FExtensions := CreateSubObject<TOpenAPIExtensions>;
end;

{ TOpenAPIModelReference }

procedure TOpenAPIModelReference.SetReference(const AValue: TOpenAPIReference);
begin
  SetOwned<TOpenAPIReference>(FReference, AValue);
end;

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

procedure TOpenAPIModelExtensibleMap<T>.SetExtensions(const AValue: TOpenAPIExtensions);
begin
  // A map isn't a TOpenAPIModel, so it frees the replaced object itself
  if AValue = FExtensions then
    Exit;
  FExtensions.Free;
  FExtensions := AValue;
end;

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

{ TOpenAPIOrderedDictionary<K, V> }

destructor TOpenAPIOrderedDictionary<K, V>.Destroy;
begin
  inherited;
  FValueCollection.Free;
  FKeyCollection.Free;
  FOrder.Free;
end;

function TOpenAPIOrderedDictionary<K, V>.GetOrder: TList<K>;
begin
  // Created on first use: the inherited constructors can add pairs before this class could create it
  if not Assigned(FOrder) then
    FOrder := TList<K>.Create;
  Result := FOrder;
end;

procedure TOpenAPIOrderedDictionary<K, V>.KeyNotify(const Key: K; Action: TCollectionNotification);
begin
  inherited;
  case Action of
    cnAdded:
      GetOrder.Add(Key);
    cnRemoved, cnExtracted:
      // Clear sets Count to 0 before notifying each key: the whole order goes at once, not key by key
      if Count = 0 then
        GetOrder.Clear
      else
        GetOrder.Remove(Key);
  end;
end;

function TOpenAPIOrderedDictionary<K, V>.GetPair(AIndex: Integer): TPair<K, V>;
begin
  Result.Key := FOrder[AIndex];
  Result.Value := Items[Result.Key];
end;

function TOpenAPIOrderedDictionary<K, V>.DoGetEnumerator: TEnumerator<TPair<K, V>>;
begin
  Result := GetEnumerator;
end;

function TOpenAPIOrderedDictionary<K, V>.GetEnumerator: TOrderedPairEnumerator;
begin
  Result := TOrderedPairEnumerator.Create(Self);
end;

function TOpenAPIOrderedDictionary<K, V>.ToArray: TArray<TPair<K, V>>;
var
  LIndex: Integer;
begin
  SetLength(Result, Count);
  for LIndex := 0 to Count - 1 do
    Result[LIndex] := GetPair(LIndex);
end;

function TOpenAPIOrderedDictionary<K, V>.GetOrderedKeys: TOrderedKeyCollection;
begin
  if not Assigned(FKeyCollection) then
    FKeyCollection := TOrderedKeyCollection.Create(Self);
  Result := FKeyCollection;
end;

function TOpenAPIOrderedDictionary<K, V>.GetOrderedValues: TOrderedValueCollection;
begin
  if not Assigned(FValueCollection) then
    FValueCollection := TOrderedValueCollection.Create(Self);
  Result := FValueCollection;
end;

{ TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator }

constructor TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator.Create(AMap: TOpenAPIOrderedDictionary<K, V>);
begin
  inherited Create;
  FMap := AMap;
  FMap.GetOrder;
  FIndex := -1;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator.GetCurrent: TPair<K, V>;
begin
  Result := FMap.GetPair(FIndex);
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator.DoGetCurrent: TPair<K, V>;
begin
  Result := GetCurrent;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FMap.Count;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedPairEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator }

constructor TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator.Create(AMap: TOpenAPIOrderedDictionary<K, V>);
begin
  inherited Create;
  FMap := AMap;
  FMap.GetOrder;
  FIndex := -1;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator.GetCurrent: K;
begin
  Result := FMap.FOrder[FIndex];
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator.DoGetCurrent: K;
begin
  Result := GetCurrent;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FMap.Count;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator }

constructor TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator.Create(AMap: TOpenAPIOrderedDictionary<K, V>);
begin
  inherited Create;
  FMap := AMap;
  FMap.GetOrder;
  FIndex := -1;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator.GetCurrent: V;
begin
  Result := FMap.Items[FMap.FOrder[FIndex]];
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator.DoGetCurrent: V;
begin
  Result := GetCurrent;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FMap.Count;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection }

constructor TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection.Create(AMap: TOpenAPIOrderedDictionary<K, V>);
begin
  inherited Create;
  FMap := AMap;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection.GetCount: Integer;
begin
  Result := FMap.Count;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection.DoGetEnumerator: TEnumerator<K>;
begin
  Result := GetEnumerator;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection.GetEnumerator: TOrderedKeyEnumerator;
begin
  Result := TOrderedKeyEnumerator.Create(FMap);
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedKeyCollection.ToArray: TArray<K>;
begin
  Result := FMap.GetOrder.ToArray;
end;

{ TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection }

constructor TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection.Create(AMap: TOpenAPIOrderedDictionary<K, V>);
begin
  inherited Create;
  FMap := AMap;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection.GetCount: Integer;
begin
  Result := FMap.Count;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection.DoGetEnumerator: TEnumerator<V>;
begin
  Result := GetEnumerator;
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection.GetEnumerator: TOrderedValueEnumerator;
begin
  Result := TOrderedValueEnumerator.Create(FMap);
end;

function TOpenAPIOrderedDictionary<K, V>.TOrderedValueCollection.ToArray: TArray<V>;
var
  LIndex: Integer;
begin
  SetLength(Result, FMap.Count);
  for LIndex := 0 to FMap.Count - 1 do
    Result[LIndex] := FMap.Items[FMap.FOrder[LIndex]];
end;

{ TOpenAPIOwnedMap<K, V> }

constructor TOpenAPIOwnedMap<K, V>.Create;
begin
  inherited Create;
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

{ TOpenAPIExtensions }

procedure TOpenAPIExtensions.SetValues(const AValue: TJSONObject);
begin
  SetOwned<TJSONObject>(FValues, AValue);
end;

end.
