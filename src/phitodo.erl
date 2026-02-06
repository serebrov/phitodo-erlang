-module(phitodo).

%% Entry point for escript
-export([main/1]).

main(Args) ->
    phitodo_cli:main(Args).
