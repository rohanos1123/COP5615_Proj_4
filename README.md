# COP 5615 Project 4
## Rohan Rao UFID: 82869832
## Tomas Rivera UFID: 16024253
## [Video Demonstration Link](https://youtu.be/jl0gttFtpxc)

## API
### Execution Instructions
In order to run the project, you must have Erlang OTP 27 or higher installed as this project leverages the JSON standard library introduced in that version.
To compile the project, run:
* `erlc src/client.erl src/server.erl src/userops.erl src/api.erl`

The API takes a single optional argument, the address it will bind to (default localhost).
The API will always be exposed over HTTP on port 8080.

To start the API under localhost, run:
* `erl -noshell -s api start localhost`

The client is operated through the erlang interactive shell, using the exported functions to make calls to the API.
The client must first be initialized by calling `client:start`, which takes the address of the API as a single optional argument.
To run the client and test all of the API routes, including error handling, run the following:
* Start the interactive shell by running `erl`.
* Within the interactive shell, run the following:
```
URL = client:start(localhost).

client:register(URL, "alice", "alice-pass").
client:register(URL, "bob", "bob-pass").
client:login(URL, "alice", "wrong-password").
Alice = client:login(URL, "alice", "alice-pass").
Bob = client:login(URL, "bob", "bob-pass").

SUBREDDIT = "TestSub".
client:create_subreddit(URL, Alice, SUBREDDIT, "Sample subreddit").
client:join_subreddit(URL, Bob, SUBREDDIT).
client:create_post(URL, Alice, SUBREDDIT, "Hello World", "Hello from ereddit API").
[{PostID, _, _, _, _, _, _, _}] = client:get_posts_subreddit(URL, SUBREDDIT).
client:get_feed(URL, Bob).

client:create_comment(URL, Bob, PostID, "First comment").
[{CommentID, _, _, _, _, _, _}] = client:get_comments(URL, PostID).
client:create_comment(URL, Alice, CommentID, "Reply to Bob").
client:get_comments(URL, CommentID).

client:upvote(URL, Bob, PostID).
client:get_posts_subreddit(URL, SUBREDDIT).
client:downvote(URL, Bob, PostID).
client:get_posts_subreddit(URL, SUBREDDIT).

client:send_dms(URL, Alice, "bob", "Hi Bob").
client:get_dms(URL, Bob, "alice").
client:send_dms(URL, Bob, "alice", "Hi Alice").
client:get_dms(URL, Alice, "bob").

client:leave_subreddit(URL, Bob, SUBREDDIT).
client:logout(URL, Bob).
client:get_feed(URL, Bob).
client:logout(URL, Alice).

client:stop().
```

### Output:
* The API instance will print a log of each request message received.
* The client instance will print a log of each response message received, followed by an acknowledgement of the success or failure of the operation.
* For API calls that return content, the client will also print the parsed content as well.

### Working Components
* All existing components of the engine have API endpoints, including account registration, create, join, and leave subreddit, text posts, comments, upvotes, downvotes, karma computation, post feed retrieval, and direct messaging.
* Clients operate entirely over the REST API interface.
* Multiple clients can send requests to the same API server.
* API interface follows official reddit API interface relatively closely, with similar endpoints and arguments.

## Simulator
### Execution Instructions
To compile the project, run:
* `erlc src/client.erl src/server.erl src/userops.erl src/simulator.erl`

The simulator takes two arguments for its simulation:
1. The number of users (clients) that will be simulated.
2. The maximum number of requests each user can make before terminating.

To run the simulator, run:
* `escript -c src/simulator.erl numUsers maxRequests`

For example, to run the simulator for 100 users each for a maximum of 10 requests, run:
* `escript -c src/simulator.erl 100 10`

### Output:
* The program prints `Simulating N users with up to M requests each...` at the start of the simulation.
* Once concluded the program prints:
    * Total amount of time taken to simulate for the given input in microseconds
    * Number of requests that succeeded compared to the total, along with the number of requests per second
    * Average round trip time for messages in microseconds.
    * Total number of connection interruptions.
    * The lifetime user count for each of the top 10 ranked subreddits.
    * The final subscriber count for each the top 10 ranked subreddits.
    * The final post count for each the top 10 ranked subreddits.

### Working Components
* All components of the engine, including account registration, create, join, and leave subreddit, text posts, comments, upvotes, downvotes, karma computation, post feed retrieval, and direct messaging.
* Simulation with only 1 server and an arbitrary n clients.
* Live connection and disconnection of users through random connection failures during simulation.
* Simulation of Zipf distribution on the number of subreddit members and the number of posts.

### Largest Simulations Tested
* 2500 users, 100 required requests
* Took 3 minutes and 13 seconds
* Command: `escript -c src/simulator.erl 2500 100`
* Output:
```
Simulating 2500 users with up to 100 requests each...
Took 193.19 seconds
235245 of 250000 requests succeeded (1294.04 requests/sec)
Average round trip time: 1653.57 milliseconds
Total connection interruptions: 258
Top 10 Subreddit Lifetime User Counts: [380,177,119,102,82,63,47,48,38,40]
Top 10 Subreddit Final Subscriber Counts: [220,91,64,58,51,28,29,27,23,24]
Top 10 Subreddit Final Post Counts: [1935,812,602,539,401,305,204,280,204,227]
```

* 10000 users, 25 required requests
* Took 2 minutes and 56 seconds
* Command: `escript -c src/simulator.erl 10000 25`
* Output:
```
Simulating 10000 users with up to 25 requests each...
Took 175.65 seconds
232845 of 250000 requests succeeded (1423.28 requests/sec)
Average round trip time: 5672.51 milliseconds
Total connection interruptions: 267
Top 10 Subreddit Lifetime User Counts: [1483,750,512,359,299,248,227,195,148,146]
Top 10 Subreddit Final Subscriber Counts: [765,381,261,189,154,120,123,94,72,69]
Top 10 Subreddit Final Post Counts: [1557,808,499,335,344,270,228,202,165,172]
```