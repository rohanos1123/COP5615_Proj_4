-module(simulator).
-export([main/1, create_user/4]).

-define(NEW_USER_MAX_TIMEOUT_INTERVAL, 1000).
-define(USER_ACTION_MAX_TIMEOUT_INTERVAL, 50).
-define(USER_DISCONNECT_LIKELIHOOD, 50).
-define(CONNECTION_TIMEOUT_INTERVAL, 3000).
-define(SUBREDDIT_GROUP_COUNT, 500).

measure_running_time(Fun) ->
    Start = erlang:monotonic_time(microsecond),
    Result = Fun(),
    Duration = erlang:monotonic_time(microsecond) - Start,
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

% prob should make this a binary search later but for now this will do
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

get_random_request(Token, Subreddit, {Membership, RemainingPosts, Target}) ->
    Browse = {get_posts_subreddit, {Subreddit}},
    Leave = {leave_subreddit, {Token, Subreddit}},
    SubredditRequests = case Membership of % chooses possible requests based on status in sub
        new ->
            [{create_subreddit, {Token, Subreddit, "description"}}];
        visitor ->
            [{join_subreddit, {Token, Subreddit}}, Browse];
        member when RemainingPosts > 0 ->
            [{create_post, {Token, Subreddit, "title", "contents"}}, Leave, Browse];
        member ->
            [Leave, Browse]
    end,
    ContentRequests = case Target of % actions user can randomly perform at any time
        none ->
            [];
        _ ->
            [ {get_comments, {Target}}
            , {create_comment, {Token, Target, "comment"}}
            , {upvote, {Token, Target}}
            , {downvote, {Token, Target}}]
    end,
    random_list_element([{get_feed, {Token}} | SubredditRequests] ++ ContentRequests).

update_user(create_subreddit, {failed}, {new, RemainingPosts, Target}) ->
    % someone else created sub first; join existing instead
    {visitor, RemainingPosts, Target};
update_user(create_subreddit, {success}, {_, RemainingPosts, Target}) ->
    % successfully created; become a member
    {member, RemainingPosts, Target};
update_user(join_subreddit, {success}, {_, RemainingPosts, Target}) ->
    % joined successfully
    {member, RemainingPosts, Target};
update_user(leave_subreddit, {success}, {_, RemainingPosts, Target}) ->
    % left current; look for new subs
    {visitor, RemainingPosts, Target};
update_user(create_post, {success}, {Membership, RemainingPosts, Target}) ->
    {Membership, RemainingPosts - 1, Target};
update_user(_, {success, Result = [_ | _]}, {Membership, RemainingPosts, _}) ->
    {Membership, RemainingPosts, element(1, random_list_element(Result))};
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
            Subreddit = "subreddit_" ++ integer_to_list(Rank),
            NumPosts = ?SUBREDDIT_GROUP_COUNT / Rank,
            {Rank, user_request_loop(Server, Token, Subreddit, MaxRequests, {new, NumPosts, none}, InitialTotals)};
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
    Result = receive
        {ready, Server} ->
            [spawn(simulator, create_user, [UserNumber, Server, MaxRequests, Main]) || UserNumber <- lists:seq(1, UserCount)],
            await_user_completion(UserCount, Server, {0, 0, 0, 0}, [])
    end,
    exit(Server, kill),
    Result.

main([NumUsers, NumRequests]) ->
    UserCount = list_to_integer(NumUsers),
    MaxRequests = list_to_integer(NumRequests),
    io:format("Simulating ~p users with up to ~p requests each~n", [UserCount, MaxRequests]),
    Simulation = fun() -> run_simulation(UserCount, MaxRequests) end,
    {Duration, Result} = measure_running_time(Simulation),
    {{Sent, Succeeded, ReplyTime, Interruptions}, Groups} = Result,
    Rate = Sent * 1000000 / max(Duration, 1),
    io:format("Took ~p microseconds~n", [Duration]),
    io:format("~p of ~p requests succeeded (~p requests/sec)~n", [Succeeded, Sent, Rate]),
    io:format("Average round trip time ~p microseconds~n", [ReplyTime / Sent]),
    io:format("Total connection interruptions: ~p~n", [Interruptions]),
    RankCounts = get_element_counts(Groups),
    lists:foreach(
    fun(Rank) ->
        Count = case maps:find(Rank, RankCounts) of
            {ok, RecordedCount} -> RecordedCount;
            _ -> 0
        end,
        io:format("Subreddit Rank ~p Users: ~p~n", [Rank, Count])
    end, lists:seq(1, 10)).