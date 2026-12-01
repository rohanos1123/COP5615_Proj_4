-module(simulator).
-export([main/1, create_user/4]).

-define(NEW_USER_MAX_TIMEOUT_INTERVAL, 1000).
-define(USER_ACTION_MAX_TIMEOUT_INTERVAL, 50).
-define(USER_DISCONNECT_LIKELIHOOD, 1000).
-define(CONNECTION_TIMEOUT_INTERVAL, 3000).
-define(SUBREDDIT_GROUP_COUNT, 500).
-define(REPOST_LIKELIHOOD, 50).
-define(REPOST_PREFIX, "REPOST: ").

measure_running_time(Fun) ->
    Start = erlang:monotonic_time(millisecond),
    Result = Fun(),
    Duration = erlang:monotonic_time(millisecond) - Start,
    {Duration, Result}.

random_wait(Time) ->
    timer:sleep(rand:uniform(Time)).

random_list_element(List) ->
    lists:nth(rand:uniform(length(List)), List).

get_element_counts([], UniqueCounts) ->
    UniqueCounts;
get_element_counts([Element | Remainder], UniqueCounts) ->
    NewCount = case maps:find(Element, UniqueCounts) of
        {ok, Count} -> Count + 1;
        _ -> 1
    end,
    NewCounts = maps:put(Element, NewCount, UniqueCounts),
    get_element_counts(Remainder, NewCounts).
get_element_counts(Elements) ->
    get_element_counts(Elements, #{}).

get_subreddit_name(Rank) ->
    "subreddit_" ++ integer_to_list(Rank).

get_subreddit_counts(Ranks, Groups) ->
    RankCounts = get_element_counts(Groups),
    Subscribers = get_element_counts([Name || [Name] <- ets:match(subscriptions, {'_', '$1', '_'})]),
    Posts = get_element_counts([Name || [Name] <- ets:match(posts, {'_', '$1', '_', '_', '_', '_', '_', '_'})]),
    Names = [get_subreddit_name(Rank) || Rank <- Ranks],
    UserCounts = [maps:get(Rank, RankCounts, 0) || Rank <- Ranks],
    SubscriberCounts = [maps:get(Name, Subscribers, 0) || Name <- Names],
    PostCounts = [maps:get(Name, Posts, 0) || Name <- Names],
    {UserCounts, SubscriberCounts, PostCounts}.

get_bucket([_], _, _, Bucket) ->
    Bucket;
get_bucket([Wieght | Remainder], WeightSum, Sample, Bucket) ->
    NewSum = WeightSum + Wieght,
    case Sample =< NewSum of
        true -> Bucket;
        false -> get_bucket(Remainder, NewSum, Sample, Bucket + 1)
    end.

zipf_sample(N, P) ->
    BucketWeights = [math:pow(M, -P) || M <- lists:seq(1, N)],
    Max = lists:sum(BucketWeights),
    Sample = rand:uniform() * Max,
    get_bucket(BucketWeights, 0, Sample, 1).
zipf_sample(N) ->
    zipf_sample(N, 1).

% client sim
await_live_connection() ->
    case rand:uniform(?USER_DISCONNECT_LIKELIHOOD) of
        ?USER_DISCONNECT_LIKELIHOOD ->
            % io:format("Connection interrupted~n"),
            timer:sleep(?CONNECTION_TIMEOUT_INTERVAL),
            1 + await_live_connection();
        _ -> 0
    end.

send_request_live(Server, Command, Args) ->
    Server ! {Command, Args, self()},
    receive
        Result -> Result
    end.

send_request(Server, Command, Args) -> % basically same api as client but with returned results
    Interruptions = await_live_connection(),
    {ReplyTime, Result} = measure_running_time(fun() -> send_request_live(Server, Command, Args) end),
    {Result, ReplyTime, Interruptions}.

get_post_request(Token, Subreddit, {PostID, _, _, Title, Contents, _, _, _}) -> % requested post is a repost
    case rand:uniform(?REPOST_LIKELIHOOD) of
        ?REPOST_LIKELIHOOD ->
            RepostContents = ?REPOST_PREFIX ++ PostID ++ "\n\n" ++ Contents,
            {create_post, {Token, Subreddit, Title, RepostContents}};
        _ ->
            get_post_request(Token, Subreddit, none)
    end;
get_post_request(Token, Subreddit, _) -> % requested post is new
    Number = integer_to_list(erlang:unique_integer([positive, monotonic])),
    {create_post, {Token, Subreddit, "title " ++ Number, "contents " ++ Number}}.

get_random_request(Token, Subreddit, {Membership, RemainingPosts, Target, {Peer, ReplyTo}}) ->
    Browse = {get_posts_subreddit, {Subreddit}},
    Leave = {leave_subreddit, {Token, Subreddit}},
    SubredditRequests = case Membership of % chooses possible requests based on status in sub
        new ->
            [{create_subreddit, {Token, Subreddit, "description"}}];
        visitor ->
            [{join_subreddit, {Token, Subreddit}}, Browse];
        member when RemainingPosts > 0 ->
            [create_post, Leave, Browse];
        member ->
            [Leave, Browse]
    end,
    ContentRequests = case Target of % actions user can randomly perform at any time
        none ->
            [];
        _ ->
            TargetID = element(1, Target),
            [ {get_comments, {TargetID}}
            , {create_comment, {Token, TargetID, "comment"}}
            , {upvote, {Token, TargetID}}
            , {downvote, {Token, TargetID}}]
    end,
    DMRequests = case ets:member(user_info, Peer) of % DM actions user can randomly perform
        true ->
            Message = case ReplyTo of
                none -> "msg to peer";
                MessageID -> "reply to msg: " ++ integer_to_list(MessageID)
            end,
            [{send_dm, {Token, Peer, Message}}, {get_dm, {Token, Peer}}];
        false ->
            []
    end,
    Requests = [{get_feed, {Token}} | SubredditRequests] ++ ContentRequests ++ DMRequests,
    case random_list_element(Requests) of
        create_post -> get_post_request(Token, Subreddit, Target);
        Request -> Request
    end.

update_user(create_subreddit, {failed}, {new, RemainingPosts, Target, PeerDM}) ->
    % someone else created sub first; join existing instead
    {visitor, RemainingPosts, Target, PeerDM};
update_user(create_subreddit, {success}, {_, RemainingPosts, Target, PeerDM}) ->
    % successfully created; become a member
    {member, RemainingPosts, Target, PeerDM};
update_user(join_subreddit, {success}, {_, RemainingPosts, Target, PeerDM}) ->
    % joined successfully
    {member, RemainingPosts, Target, PeerDM};
update_user(leave_subreddit, {success}, {_, RemainingPosts, Target, PeerDM}) ->
    % left current; look for new subs
    {visitor, RemainingPosts, Target, PeerDM};
update_user(create_post, {success}, {Membership, RemainingPosts, Target, PeerDM}) ->
    {Membership, RemainingPosts - 1, Target, PeerDM};
update_user(Command, {success, Result = [_ | _]}, {Membership, RemainingPosts, _, PeerDM})
when Command == get_feed; Command == get_posts_subreddit; Command == get_comments ->
    {Membership, RemainingPosts, random_list_element(Result), PeerDM};
update_user(get_dm, {success, Messages}, {Membership, RemainingPosts, Target, {Peer, _}}) ->
    Incoming = [MessageID || {MessageID, _, Sender, _, _} <- Messages, Sender == Peer],
    NewPeerDM = case Incoming of
        [] -> {Peer, none};
        _ -> {Peer, random_list_element(Incoming)}
    end,
    {Membership, RemainingPosts, Target, NewPeerDM};
update_user(send_dm, {success}, {Membership, RemainingPosts, Target, {Peer, _}}) ->
    {Membership, RemainingPosts, Target, {Peer, none}};
update_user(_, _, State) ->
    State.

user_request_loop(_, _, _, 0, _, Totals) ->
    Totals;
user_request_loop(Server, Token, Subreddit, RemainingRequests, State, {Sent, Succeeded, ReplyTime, Interruptions}) ->
    random_wait(?USER_ACTION_MAX_TIMEOUT_INTERVAL),
    {Command, Args} = get_random_request(Token, Subreddit, State),
    {Reply, Elapsed, Pauses} = send_request(Server, Command, Args),
    NewState = update_user(Command, Reply, State),
    NewSucceeded = case Reply of
        {failed} -> Succeeded;
        _ -> Succeeded + 1
    end,
    Totals = {Sent + 1, NewSucceeded, ReplyTime + Elapsed, Interruptions + Pauses},
    user_request_loop(Server, Token, Subreddit, RemainingRequests - 1, NewState, Totals).

create_user(UserNumber, Server, MaxRequests, Main) ->
    random_wait(?NEW_USER_MAX_TIMEOUT_INTERVAL),
    Username = "user_" ++ integer_to_list(UserNumber),
    Credentials = {Username, "simulator"},
    % send initial registration and login
    {Registration, _, RegisterPauses} = send_request(Server, user_register, Credentials),
    {Login, _, LoginPauses} = case Registration of
        {success} -> send_request(Server, login, Credentials);
        Failure -> {Failure, 0, 0}
    end,
    InitialTotals = {0, 0, 0, RegisterPauses + LoginPauses},
    {Group, Totals} = case Login of
        {success, Token} ->
            Rank = zipf_sample(?SUBREDDIT_GROUP_COUNT),
            Subreddit = get_subreddit_name(Rank),
            NumPosts = ?SUBREDDIT_GROUP_COUNT / Rank,
            PeerNumber = UserNumber + (UserNumber rem 2) * 2 - 1,
            Peer = "user_" ++ integer_to_list(PeerNumber),
            {Rank, user_request_loop(Server, Token, Subreddit, MaxRequests, {new, NumPosts, none, {Peer, none}}, InitialTotals)};
        _ ->
            {none, InitialTotals}
    end,
    Main ! {done, Server, Group, Totals}.

% server sim
start_server(Main) ->
    Tables = [user_auth, user_info, subreddits, posts, likes, comments, session, direct_msg, subscriptions],
    server:create_tables(Tables),
    Main ! {ready, self()},
    server:listen().

await_user_completion(0, _, Totals, Groups) ->
    {Totals, Groups};
await_user_completion(Remaining, Server, {Sent, Succeeded, ReplyTime, Interruptions}, Groups) ->
    receive
        {done, Server, Group, {UserSent, UserSucceeded, UserReplyTime, UserInterruptions}} ->
            Totals = {Sent + UserSent, Succeeded + UserSucceeded, ReplyTime + UserReplyTime, Interruptions + UserInterruptions},
            await_user_completion(Remaining - 1, Server, Totals, [Group | Groups])
    end.

% entrypoint
run_simulation(UserCount, MaxRequests) ->
    Main = self(),
    Server = spawn(fun() -> start_server(Main) end),
    {Result, Groups} = receive
        {ready, Server} ->
            [spawn(simulator, create_user, [UserNumber, Server, MaxRequests, Main]) || UserNumber <- lists:seq(1, UserCount)],
            await_user_completion(UserCount, Server, {0, 0, 0, 0}, [])
    end,
    SubredditData = get_subreddit_counts(lists:seq(1, 10), Groups),
    exit(Server, kill),
    {Result, SubredditData}.

main([NumUsers, NumRequests]) ->
    UserCount = list_to_integer(NumUsers),
    MaxRequests = list_to_integer(NumRequests),
    io:format("Simulating ~p users with up to ~p requests each...~n", [UserCount, MaxRequests]),
    Simulation = fun() -> run_simulation(UserCount, MaxRequests) end,
    {DurationMS, {Result, {UserCounts, SubscriberCounts, PostCounts}}} = measure_running_time(Simulation),
    Duration = DurationMS / 1_000,
    {Sent, Succeeded, ReplyTime, Interruptions} = Result,
    Rate = Sent / max(Duration, 1),
    io:format("Took ~.2f seconds~n", [Duration]),
    io:format("~p of ~p requests succeeded (~.2f requests/sec)~n", [Succeeded, Sent, Rate]),
    io:format("Average round trip time: ~.2f milliseconds~n", [ReplyTime / Sent]),
    io:format("Total connection interruptions: ~p~n", [Interruptions]),
    io:format("Top 10 Subreddit Lifetime User Counts: ~w~n", [UserCounts]),
    io:format("Top 10 Subreddit Final Subscriber Counts: ~w~n", [SubscriberCounts]),
    io:format("Top 10 Subreddit Final Post Counts: ~w~n", [PostCounts]).
