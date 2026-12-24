#!/bin/bash

# Prompt for variables
read -p "Enter the Jamf Pro URL (e.g., https://your.jamf.server:8443): " jamfUrl
read -p "Enter the Package IDs (comma-separated): " packageIds
read -p "Enter your Jamf Pro username: " apiUser
read -sp "Enter your Jamf Pro password: " apiPassword
echo

# Variable declarations
bearerToken=""
tokenExpirationEpoch="0"

getBearerToken() {
    tokenResponse=$(curl -s -u "$apiUser:$apiPassword" "$jamfUrl/api/v1/auth/token" -X POST)
    bearerToken=$(echo "$tokenResponse" | plutil -extract token raw -)
    if [ -z "$bearerToken" ] || [ "$bearerToken" == "null" ]; then
        echo "Failed to get token. Please check your username and password."
        exit 1
    fi
    tokenExpiration=$(echo "$tokenResponse" | plutil -extract expires raw - | awk -F . '{print $1}')
    tokenExpirationEpoch=$(date -j -f "%Y-%m-%dT%T" "$tokenExpiration" +"%s")
}

checkTokenExpiration() {
    nowEpochUTC=$(date -j -f "%Y-%m-%dT%T" "$(date -u +"%Y-%m-%dT%T")" +"%s")
    if [[ $tokenExpirationEpoch -gt $nowEpochUTC ]]; then
        echo "Token valid until the following epoch time: $tokenExpirationEpoch"
    else
        echo "No valid token available, getting new token"
        getBearerToken
    fi
}

invalidateToken() {
    responseCode=$(curl -w "%{http_code}" -H "Authorization: Bearer ${bearerToken}" $jamfUrl/api/v1/auth/invalidate-token -X POST -s -o /dev/null)
    if [[ ${responseCode} == 204 ]]; then
        echo "Token successfully invalidated"
        bearerToken=""
        tokenExpirationEpoch="0"
    elif [[ ${responseCode} == 401 ]]; then
        echo "Token already invalid"
    else
        echo "An unknown error occurred invalidating the token"
    fi
}

# Get a valid token
getBearerToken

# Convert comma-separated packageIds to an array
IFS=',' read -r -a packageIdArray <<< "$packageIds"

# Loop through each package ID and delete the package
for packageId in "${packageIdArray[@]}"; do
    deleteResponse=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE -L "$jamfUrl/JSSResource/packages/id/$packageId" -H "Accept: application/xml" -H "Authorization: Bearer $bearerToken")

    # Check the response
    if [ "$deleteResponse" -eq 200 ]; then
        echo "Package ID $packageId deleted successfully."
    elif [ "$deleteResponse" -eq 404 ]; then
        echo "Package ID $packageId not found."
    else
        echo "Failed to delete package ID $packageId. HTTP response code: $deleteResponse"
    fi
done

# Invalidate the token
invalidateToken
