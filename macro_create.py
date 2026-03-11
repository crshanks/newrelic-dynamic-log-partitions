#!/usr/bin/env -S uv run --script

# /// script
# requires-python = ">=3.9"
# dependencies = [
#     "requests",
#     "rich",
# ]
# ///

import argparse
import getpass
import os
import sys

import requests
import rich


NG_QUERY = """
mutation CreateMacro($name: String!, $expression: String!, $numParameters: Int, $orgId: ID!) {
  entityManagementCreateNrqlMacro(
    nrqlMacroEntity: {expression: $expression, name: $name, numParameters: $numParameters, scope: {type: ORGANIZATION, id: $orgId}}
  ) {
    entity {
      id
      name
      expression
      numParameters
    }
  }
}
"""

ORG_ID_QUERY = """
query MyOrganizationId {
  actor {
    organization {
      id
    }
  }
}"""

HEADERS = {
    'Content-Type': 'application/json'
}

URLS = {
    "PROD": "https://api.newrelic.com/graphql",
    "EU": "https://api.eu.newrelic.com/graphql",
    "STAGING": "https://staging-api.newrelic.com/graphql"
}

def execute_graphql_query(api_key: str, url: str, variables: dict) -> dict:
    headers = HEADERS | {"Api-Key": api_key}
    payload = {
        "query": NG_QUERY,
        "variables": variables
    }
    response = requests.post(url, json=payload, headers=headers)
    response.raise_for_status()
    return response.json()

def get_org_id(api_key: str, url: str) -> str:
    payload = {
        "query": ORG_ID_QUERY,
    }
    headers = HEADERS | {"Api-Key": api_key}
    response = requests.post(url, json=payload, headers=headers)
    response.raise_for_status()
    return response.json()["data"]["actor"]["organization"]["id"]

def main() -> None:
    parser = argparse.ArgumentParser(description="Create a new NRQL macro")
    parser.add_argument("name", help="The macro's name")
    parser.add_argument("expression", help="The NRQL expression")
    parser.add_argument("--num-parameters", type=int, help="The number of parameters in the macro")
    parser.add_argument("--api-key", help="New Relic API key (or set NR_API_KEY env var, or will prompt interactively)")
    parser.add_argument("--env",
                        type=lambda s: s.upper(),
                        default="PROD",
                        choices=list(URLS.keys()),
                        help="Environment to query (default: PROD)")

    args = parser.parse_args()

    # Get API key from args, environment, or interactive prompt
    try:
        api_key = args.api_key or os.environ.get("NR_API_KEY") or getpass.getpass("Enter New Relic API Key: ")
    except (KeyboardInterrupt, EOFError):
        print("\nError: API key required", file=sys.stderr)
        sys.exit(1)

    if not api_key:
        print("Error: API key cannot be empty", file=sys.stderr)
        sys.exit(1)

    url = URLS[args.env]

    variables = {
        "name": args.name,
        "expression": args.expression,
        "numParameters": args.num_parameters,
        "orgId": get_org_id(api_key, url)
    }
    raw = execute_graphql_query(api_key, url, variables)
    rich.print(raw)

if __name__ == "__main__":
    main()
