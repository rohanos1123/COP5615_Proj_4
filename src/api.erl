-module(api).
-export([start/0, start/1, stop/0, do/1]).
-include("api_options.hrl").
-include_lib("inets/include/httpd.hrl").

start([Address]) ->
    server:start(),
    inets:start(),
    ServerAddress = case inet:parse_address(Address) of
        {ok, ServerIp} -> ServerIp;
        {error, _} -> Address % treat as hostname
    end,
    {ok, Listener} = inets:start(httpd, [
        {port, ?SERVER_PORT},
        {server_name, ?SERVER_NAME},
        {server_root, "."},
        {document_root, "."},
        {bind_address, ServerAddress},
        {modules, [api]},
        {keep_alive, false},
        {max_body_size, 65536}
    ]),
    Listener;
start(Address) ->
    start([Address]).
start() ->
    start(localhost).

stop() ->
    inets:stop().

% called for each request by inets
do(Message = #mod{method = Method, request_uri = URI, parsed_header = Headers, entity_body = Body, data = Data}) ->
    io:format("Request:~n~p~n~n", [Message]),
    Path = maps:get(path, uri_string:parse(URI)),
    case route(Method, split_path(Path), get_parameters(Body), get_token(Headers)) of
        not_found ->
            {proceed, [{status, {404, URI, not_found}} | Data]};
        {Status, Result} ->
            JSON = iolist_to_binary(json:encode(Result)),
            ResponseHeaders = [
                                {code, Status},
                                {content_type, "application/json"},
                                {content_length, integer_to_list(byte_size(JSON))}
                            ],
            {proceed, [{response, {response, ResponseHeaders, JSON}} | Data]}
    end.

route("POST", ["api", "register"], #{"user" := User, "passwd" := Password}, _) ->
    request(user_register, {User, Password}, 201);
route("POST", ["api", "login"], #{"user" := User, "passwd" := Password}, _) ->
    request(login, {User, Password}, 200);
route("POST", ["api", "logout"], _, Token) ->
    request(user_logout, {Token}, 200);
route("POST", ["api", "site_admin"], #{"name" := Name, "description" := Description}, Token) ->
    request(create_subreddit, {Token, Name, Description}, 201);
route("POST", ["api", "subscribe"], #{"sr_name" := Name, "action" := "sub"}, Token) ->
    request(join_subreddit, {Token, Name}, 200);
route("POST", ["api", "subscribe"], #{"sr_name" := Name, "action" := "unsub"}, Token) ->
    request(leave_subreddit, {Token, Name}, 200);
route("POST", ["api", "submit"], #{"sr" := Name, "title" := Title, "text" := Contents}, Token) ->
    request(create_post, {Token, Name, Title, Contents}, 201);
route("POST", ["api", "comment"], #{"thing_id" := Parent, "text" := Text}, Token) ->
    request(create_comment, {Token, Parent, Text}, 201);
route("POST", ["api", "vote"], #{"id" := ID, "dir" := "1"}, Token) ->
    request(upvote, {Token, ID}, 200);
route("POST", ["api", "vote"], #{"id" := ID, "dir" := "-1"}, Token) ->
    request(downvote, {Token, ID}, 200);
route("POST", ["api", "compose"], #{"to" := Peer, "text" := Text}, Token) ->
    request(send_dm, {Token, Peer, Text}, 201);
route("GET", ["r", Name, "new"], _, _) ->
    request(get_posts_subreddit, {Name}, 200);
route("GET", ["comments", Parent], _, _) ->
    request(get_comments, {Parent}, 200);
route("GET", ["best"], _, Token) ->
    request(get_feed, {Token}, 200);
route("GET", ["message", "inbox", Peer], _, Token) ->
    request(get_dm, {Token, Peer}, 200);
route(_, _, _, _) ->
    not_found.

request(Command, Args, Status) ->
    Server = server:id(),
    Server ! {Command, Args, self()},
    receive
        {success} -> {Status, #{ok => true}};
        {success, Value} -> {Status, encode_response(Command, Value)};
        {failed} -> encode_failure()
    after ?TIMEOUT ->
        encode_failure()
    end.

encode_failure() ->
    {400, #{ok => false}}.

split_path(Path) ->
    tl(string:split(Path, "/", all)). % split and then strip entry from leading /

get_parameters(Body) ->
    maps:from_list(uri_string:dissect_query(Body)).

get_token(Headers) ->
    case proplists:get_value("authorization", Headers) of
        "Bearer " ++ Value -> list_to_integer(Value);
        _ -> none
    end.

encode_date({Date, Time}) ->
    [tuple_to_list(Date), tuple_to_list(Time)].

encode_participants({First, Second}) ->
    [list_to_binary(First), list_to_binary(Second)].

encode_response(login, Token) ->
    #{
        access_token => integer_to_binary(Token),
        token_type => <<"Bearer">>
    };
encode_response(_, Elements) ->
    #{
        type => <<"listing">>,
        data => #{children => [encode_listing_element(Element) || Element <- Elements]}
    }.

encode_listing_element({ID, Subreddit, Owner, Title, Text, Upvotes, Downvotes, CreationDate}) ->
    #{
        type => <<"post">>,
        data => #{
            id => list_to_binary(ID),
            subreddit => list_to_binary(Subreddit),
            author => list_to_binary(Owner),
            title => list_to_binary(Title),
            selftext => list_to_binary(Text),
            upvotes => integer_to_binary(Upvotes),
            downvotes => integer_to_binary(Downvotes),
            creation_date => encode_date(CreationDate)
        }
    };
encode_listing_element({ID, Author, Parent, Body, Upvotes, Downvotes, CreationDate}) ->
    #{
        type => <<"comment">>,
        data => #{
            id => list_to_binary(ID),
            parent_id => list_to_binary(Parent),
            author => list_to_binary(Author),
            body => list_to_binary(Body),
            upvotes => integer_to_binary(Upvotes),
            downvotes => integer_to_binary(Downvotes),
            creation_date => encode_date(CreationDate)
        }
    };
encode_listing_element({ID, Participants, Sender, Body, CreationDate}) ->
    #{
        type => <<"message">>,
        data => #{
            id => integer_to_binary(ID),
            participants => encode_participants(Participants),
            author => list_to_binary(Sender),
            body => list_to_binary(Body),
            creation_date => encode_date(CreationDate)
        }
    }.