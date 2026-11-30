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
* The program prints `Simulating 10000 users with up to 6 requests each...` at the start of the simulation.
* Once concluded the program prints:
    * Total amount of time taken to simulate for the given input in microseconds
    * Number of requests that succeeded compared to the total, along with the number of requests per second
    * Average round trip time for messages in microseconds.
    * Total number of connection interruptions.
    * The subscriber count for each the top 10 ranked subreddits.

### Working Components
* All components of the engine, including account registration, create, join, and leave subreddit, text posts, comments, upvotes, downvotes, karma computation, post feed retrieval, and direct messaging.
* Simulation with only 1 server and an arbitrary n clients.
* Live connection and disconnection of users through random connection failures during simulation.
* Simulation of Zipf distribution on the number of subreddit members and the number of posts.

### Largest Simulation Tested
* 2500 users, 100 required requests
* Took 3 minutes and 12 seconds
* Command: `escript -c src/simulator.erl 2500 100`
* Output:
```
Simulating 2500 users with up to 100 requests each...
Took 191.574 seconds
231087 of 250000 requests succeeded (1304.978755.2 requests/sec)
Average round trip time 1661.119704 milliseconds
Total connection interruptions: 283
Top 10 Subreddit User Counts: [360,173,129,88,78,67,52,37,48,41]
```