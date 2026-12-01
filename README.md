# COP 5615 Project 4
## Rohan Rao UFID: 82869832
## Tomas Rivera UFID: 16024253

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

### Largest Simulation Tested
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