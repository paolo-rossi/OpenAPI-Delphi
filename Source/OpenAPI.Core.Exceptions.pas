{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Core.Exceptions;

interface

uses
  System.SysUtils, System.Classes;

type
  EOpenAPIException = class(Exception);
  EOpenAPISchemaException = class(EOpenAPIException);

  /// <summary>
  ///   Raised when a document is loaded with errors (e.g. a JSON value of the wrong type for a member, which is left
  ///   unset). The document is loaded anyway: Errors lists what went wrong
  /// </summary>
  EOpenAPILoadException = class(EOpenAPIException)
  private
    FErrors: TArray<string>;
  public
    constructor Create(const AErrors: TArray<string>);

    /// <summary>
    ///   The errors logged while the document was read, one per problem
    /// </summary>
    property Errors: TArray<string> read FErrors;
  end;


implementation

{ EOpenAPILoadException }

constructor EOpenAPILoadException.Create(const AErrors: TArray<string>);
begin
  inherited Create('The document was loaded with errors:' + sLineBreak + string.Join(sLineBreak, AErrors));
  FErrors := AErrors;
end;

end.
