-module(client).
-compile(export_all).
-compile(nowarn_export_all). 
-include("api_options.hrl").

% BaseURL is the api address, ie. "http://localhost:8080".
register(BaseURL, Username, Password) ->
    case post(BaseURL, "/api/register", none, [{"user", Username}, {"passwd", Password}]) of
        {success} -> 
            io:format("Client: Successful Register~n");
        {failed} -> 
            io:format("Client: Failed Register~n")
    end. 


login(BaseURL, Username, Password) ->
    case post(BaseURL, "/api/login", none, [{"user", Username}, {"passwd", Password}]) of
        {success, SessionID} -> 
            io:format("Client: Login Successful ~n"), 
            SessionID; 
        {failed} -> 
            io:format("Client: Login Failed ~n"),
            -1 
    end. 


create_subreddit(BaseURL, Token, SubredditName, SubredditDescription) ->
    Fields = [{"name", SubredditName}, {"description", SubredditDescription}],
    case post(BaseURL, "/api/site_admin", Token, Fields) of
        {success} -> 
            io:format("Client: Sucessfully Created Subreddit ~n"); 
        {failed} -> 
            io:format("Client: Subreddit Creation Failed ~n")
    end. 


logout(BaseURL, Token) ->
    case post(BaseURL, "/api/logout", Token, []) of
        {success} -> 
            io:format("Client: Logout Successful ~n"); 
        {failed} -> 
            io:format("Client: Logout Failed ~n")
    end. 


create_post(BaseURL, Token, SubredditName, PostTitle, Contents) ->
    Fields = [{"sr", SubredditName}, {"title", PostTitle}, {"text", Contents}],
    case post(BaseURL, "/api/submit", Token, Fields) of
        {success} -> 
            io:format("Client: Post Created Successfully ~n"); 
        {failed} -> 
            io:format("Client: Post Creation Unsuccessful ~n")
    end. 

create_comment(BaseURL, Token, ParentID, Contents) ->
    case post(BaseURL, "/api/comment", Token, [{"thing_id", ParentID}, {"text", Contents}]) of
        {success} -> 
            io:format("Client: Comment Created Successfully ~n"); 
        {failed} -> 
            io:format("Client: Comment Creation Unsuccessful ~n")
    end. 


upvote(BaseURL, Token, ObjectID) ->
    case post(BaseURL, "/api/vote", Token, [{"id", ObjectID}, {"dir", "1"}]) of
        {success} -> 
            io:format("Client: Upvote Successful ~n");
        {failed} -> 
            io:format("Client: Upvote Failed ~n")
    end. 


downvote(BaseURL, Token, ObjectID) ->
    case post(BaseURL, "/api/vote", Token, [{"id", ObjectID}, {"dir", "-1"}]) of
        {success} -> 
            io:format("Client: Downvote Successful~n");
        {failed} -> 
            io:format("Client: Downvote Failed~n")
    end.  


get_posts_subreddit(BaseURL, SubredditName) ->
    Path = "/r/" ++ SubredditName ++ "/new",
    case get(BaseURL, Path, none) of
        {success, PostList} -> 
            io:format("Client: Post GET Successful ~n"), 
            PostList; 
        {failed} -> 
            io:format("Client: Post GET Failed ~n")
    end.


join_subreddit(BaseURL, Token, SubredditName) ->
    case post(BaseURL, "/api/subscribe", Token, [{"sr_name", SubredditName}, {"action", "sub"}]) of
        {success} -> 
            io:format("Client: Sucessfully joined subreddit ~n"); 
        {failed} -> 
            io:format("Client: Failed to join subreddit ~n")
    end. 


leave_subreddit(BaseURL, Token, SubredditName) ->
    case post(BaseURL, "/api/subscribe", Token, [{"sr_name", SubredditName}, {"action", "unsub"}]) of
        {success} -> 
            io:format("Client: Sucessfully left subreddit ~n"); 
        {failed} -> 
            io:format("Client: Failed to leave subreddit ~n")
    end. 

get_feed(BaseURL, Token) ->
    case get(BaseURL, "/best", Token) of
        {success, Feed} ->
            io:format("Client: Successfuly received Feed. ~n"), 
            Feed; 
        {failed} -> 
            io:format("Client: Failed to get feed. ~n")
    end. 


get_comments(BaseURL, ParentID) ->
    Path = "/comments/" ++ ParentID,
    case get(BaseURL, Path, none) of
        {success, CommentList} -> 
            io:format("Client: Comment Get Successful ~n"),
            CommentList;
        {failed} ->
            io:format("Client: Comment Get Failed ~n")
    end. 


send_dms(BaseURL, Token, RecipientID, Message) ->
    case post(BaseURL, "/api/compose", Token, [{"to", RecipientID}, {"text", Message}]) of
        {success} -> io:format("Client: DM sent successfully ~n");
        {failed} -> io:format("Client: Failed to send DM ~n")
    end. 


get_dms(BaseURL, Token, RecipientID) ->
    Path = "/message/inbox/" ++ RecipientID,
    case get(BaseURL, Path, Token) of
        {success, DMs} -> 
            io:format("Client: DM gotten successfully ~n"),
            DMs; 
        {failed} -> io:format("Client: Failed to get DM ~n")
    end. 


post(BaseURL, Path, Token, Fields) ->
    Request = {
                concatenate_url(BaseURL, Path),
                get_authentication_headers(Token),
                "application/x-www-form-urlencoded",
                uri_string:compose_query(Fields)
            },
    request(post, Request).

get(BaseURL, Path, Token) ->
    Request = {
                concatenate_url(BaseURL, Path),
                get_authentication_headers(Token)
            },
    request(get, Request).

concatenate_url(BaseURL, Path) ->
    string:trim(BaseURL, trailing, "/") ++ Path.

get_authentication_headers(Token) ->
    case Token of
        none ->
            [];
        _ ->
            [{"Authorization", "Bearer " ++ integer_to_list(Token)}]
    end.

start([Address]) ->
    inets:start(),
    ServerAddress = case is_atom(Address) of
        true -> atom_to_list(Address); % treat as hostname
        _ -> Address
    end,
    "http://" ++ ServerAddress ++ ":" ++ integer_to_list(?SERVER_PORT);
start(Address) ->
    start([Address]).
start() ->
    start(localhost).

stop() ->
    inets:stop().

request(Method, Request) ->
    Message = httpc:request(Method, Request, [{timeout, 10000}], [{body_format, binary}]),
    io:format("Response:~n~p~n~n", [Message]),
    case Message of
        {ok, {{_, Status, _}, _, Body}} when Status < 400 ->
            decode_response(Body);
        _ ->
            {failed}
    end.

decode_date([Date, Time]) ->
    {list_to_tuple(Date), list_to_tuple(Time)}.

decode_participants([First, Second]) ->
    {binary_to_list(First), binary_to_list(Second)}.

decode_response(Body) ->
    case json:decode(Body) of
        #{<<"ok">> := true} ->
            {success};
        #{<<"access_token">> := Token} ->
            {success, binary_to_integer(Token)};
        #{<<"type">> := <<"listing">>, <<"data">> := #{<<"children">> := Children}} -> % all content responses are listings
            {success, [decode_listing_element(Child) || Child <- Children]};
        _ ->
            {failed}
    end.

decode_listing_element(#{
                <<"type">> := <<"post">>,
                <<"data">> := #{
                                <<"id">> := ID,
                                <<"subreddit">> := Subreddit,
                                <<"author">> := Author,
                                <<"title">> := Title,
                                <<"selftext">> := Text,
                                <<"upvotes">> := Upvotes,
                                <<"downvotes">> := Downvotes,
                                <<"creation_date">> := CreationDate
                            }
            }) ->
    {
        binary_to_list(ID),
        binary_to_list(Subreddit),
        binary_to_list(Author),
        binary_to_list(Title),
        binary_to_list(Text),
        binary_to_integer(Upvotes),
        binary_to_integer(Downvotes),
        decode_date(CreationDate)
    };
decode_listing_element(#{
                <<"type">> := <<"comment">>,
                <<"data">> := #{
                                <<"id">> := ID,
                                <<"author">> := Author,
                                <<"parent_id">> := Parent,
                                <<"body">> := Body,
                                <<"upvotes">> := Upvotes,
                                <<"downvotes">> := Downvotes,
                                <<"creation_date">> := CreationDate
                            }
            }) ->
    {
        binary_to_list(ID),
        binary_to_list(Author),
        binary_to_list(Parent),
        binary_to_list(Body),
        binary_to_integer(Upvotes),
        binary_to_integer(Downvotes),
        decode_date(CreationDate)
    };
decode_listing_element(#{
                <<"type">> := <<"message">>,
                <<"data">> := #{
                                <<"id">> := ID,
                                <<"participants">> := Participants,
                                <<"author">> := Author,
                                <<"body">> := Body,
                                <<"creation_date">> := CreationDate
                            }
            }) ->
    {
        binary_to_integer(ID),
        decode_participants(Participants),
        binary_to_list(Author),
        binary_to_list(Body),
        decode_date(CreationDate)
    }.